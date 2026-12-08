import '../../data/sample_data.dart';

/// Result of parsing one spoken sentence into expense fields.
///
/// [amount] is null when nothing usable was understood — the caller then
/// shows the retry UI instead of a result card, so a misheard sentence
/// can never become a wrong expense.
class VoiceExpenseParse {
  final double? amount;
  final String categoryId;
  final String title;
  final String raw;
  // Machine-readable reason when parsing failed: 'empty' or 'no-amount'.
  final String? problem;

  const VoiceExpenseParse({
    required this.amount,
    required this.categoryId,
    required this.title,
    required this.raw,
    this.problem,
  });

  bool get ok => amount != null;
}

/// Turns a transcript like "I spent 250 on lunch at the canteen" into
/// structured expense fields. Pure Dart, no platform calls — easy to
/// reason about and safe against noisy recognizer output.
///
/// Rules of the road (anti-mistake):
/// - Only positive, sanity-capped amounts are accepted.
/// - Category matching runs against the app's real category list.
/// - The parsed values are always shown to the user for confirmation
///   before anything is saved.
class VoiceExpenseParser {
  VoiceExpenseParser._();

  // Words that carry no expense meaning — dropped when building the title.
  static const _fillers = <String>{
    'i',
    'we',
    'my',
    'me',
    'a',
    'an',
    'the',
    'spent',
    'spend',
    'spends',
    'pay',
    'paid',
    'paying',
    'add',
    'added',
    'expense',
    'expenses',
    'on',
    'for',
    'of',
    'at',
    'to',
    'from',
    'in',
    'and',
    'it',
    'was',
    'is',
    'cost',
    'costed',
    'rupees',
    'rupee',
    'rs',
    'pkr',
    'please',
    'entry',
    'record',
    'log',
    'logged',
    'today',
    'just',
    'some',
    'did',
    'bought',
  };

  // Spoken number words the recognizer may emit instead of digits.
  static const _numberWords = <String, int>{
    'zero': 0,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'thirteen': 13,
    'fourteen': 14,
    'fifteen': 15,
    'sixteen': 16,
    'seventeen': 17,
    'eighteen': 18,
    'nineteen': 19,
    'twenty': 20,
    'thirty': 30,
    'forty': 40,
    'fifty': 50,
    'sixty': 60,
    'seventy': 70,
    'eighty': 80,
    'ninety': 90,
    'hundred': 100,
    'thousand': 1000,
  };

  // Keyword → category id. Checked top to bottom, first hit wins, so the
  // specific groups (internet, groceries) are matched before the broad
  // ones (bills, shopping). "internet bill" lands on Internet, not Bills.
  static const _categoryKeywords = <String, List<String>>{
    'food': [
      'lunch',
      'dinner',
      'breakfast',
      'snack',
      'snacks',
      'food',
      'eat',
      'ate',
      'cafe',
      'coffee',
      'chai',
      'restaurant',
      'burger',
      'pizza',
      'biryani',
      'karak',
      'meal',
      'canteen',
      'shawarma',
      'sandwich',
    ],
    'transport': [
      'bus',
      'train',
      'uber',
      'careem',
      'bykea',
      'indriver',
      'rickshaw',
      'petrol',
      'fuel',
      'cab',
      'taxi',
      'ride',
      'metro',
      'ticket',
      'olan',
    ],
    'groceries': [
      'grocery',
      'groceries',
      'sabzi',
      'vegetable',
      'vegetables',
      'fruit',
      'fruits',
      'kiryana',
      'mart',
      'supermarket',
      'rice',
      'flour',
    ],
    'entertainment': [
      'movie',
      'movies',
      'netflix',
      'cinema',
      'game',
      'games',
      'spotify',
      'concert',
      'subscription',
    ],
    'internet': ['internet', 'wifi', 'ptcl', 'nayatel', 'package', 'topup'],
    'bills': [
      'bill',
      'bills',
      'electricity',
      'electric',
      'bijli',
      'gas',
      'ssgc',
      'water',
    ],
    'shopping': [
      'shopping',
      'clothes',
      'shirt',
      'shoes',
      'daraz',
      'clothing',
      'bag',
      'backpack',
    ],
  };

  // Upper sanity cap — a misheard sentence can never exceed this.
  static const double _maxAmount = 5000000;

  static VoiceExpenseParse parse(String transcript) {
    final raw = transcript.trim();
    final text = raw
        .toLowerCase()
        // Punctuation only gets in the way of token matching.
        .replaceAll(RegExp(r"[^\w\s.]"), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) {
      return const VoiceExpenseParse(
        amount: null,
        categoryId: 'others',
        title: '',
        raw: '',
        problem: 'empty',
      );
    }

    final tokens = text.split(' ').where((t) => t.isNotEmpty).toList();
    final amount = _findDigitAmount(text) ?? _findWordAmount(tokens);
    if (amount == null || amount <= 0 || amount > _maxAmount) {
      return VoiceExpenseParse(
        amount: null,
        categoryId: 'others',
        title: _buildTitle(tokens, 'others', const {}),
        raw: raw,
        problem: 'no-amount',
      );
    }

    final category = _findCategory(text, tokens);
    final title = _buildTitle(tokens, category.$1, category.$2);
    return VoiceExpenseParse(
      amount: amount,
      categoryId: category.$1,
      title: title,
      raw: raw,
    );
  }

  // ── Amount ──────────────────────────────────────────────────────────

  /// "320", "1,250", "320.50" and the spoken shorthand "2k".
  /// Word boundaries stop us from slicing numbers out of random words.
  static double? _findDigitAmount(String text) {
    final shorthand = RegExp(r'\b(\d{1,3})k\b').firstMatch(text);
    if (shorthand != null) {
      final v = double.tryParse(shorthand.group(1)!);
      if (v != null && v > 0) return v * 1000;
    }
    final m = RegExp(r'\b\d{1,6}(?:,\d{3})*(?:\.\d{1,2})?\b').firstMatch(text);
    if (m == null) return null;
    final v = double.tryParse(m.group(0)!.replaceAll(',', ''));
    if (v == null || v <= 0 || v > _maxAmount) return null;
    return v;
  }

  /// "three hundred twenty" → 320. Accumulates a run of number words,
  /// treating hundred/thousand as multipliers the way spoken math works.
  static double? _findWordAmount(List<String> tokens) {
    for (var i = 0; i < tokens.length; i++) {
      if (!_numberWords.containsKey(tokens[i])) continue;
      var current = 0.0;
      var total = 0.0;
      var j = i;
      while (j < tokens.length) {
        final w = tokens[j];
        if (w == 'and') {
          j++;
          continue;
        }
        final v = _numberWords[w];
        if (v == null) break;
        if (v == 100) {
          current = (current == 0 ? 1 : current) * 100;
        } else if (v == 1000) {
          total += (current == 0 ? 1 : current) * 1000;
          current = 0;
        } else {
          current += v;
        }
        j++;
      }
      final value = total + current;
      if (value > 0) return value;
    }
    return null;
  }

  // ── Category ────────────────────────────────────────────────────────

  /// Returns (categoryId, matchedKeywords) — the keywords are excluded
  /// from the title so "lunch 320" does not title itself "Lunch 320".
  static (String, Set<String>) _findCategory(String text, List<String> tokens) {
    for (final entry in _categoryKeywords.entries) {
      for (final kw in entry.value) {
        if (kw.contains(' ')) {
          if (text.contains(' $kw ') ||
              text.startsWith('$kw ') ||
              text.endsWith(' $kw')) {
            return (entry.key, {kw});
          }
        } else if (tokens.contains(kw)) {
          return (entry.key, {kw});
        }
      }
    }
    return ('others', const <String>{});
  }

  // ── Title ───────────────────────────────────────────────────────────

  /// Leftover meaningful words, title-cased; falls back to the category
  /// name when everything else was a filler.
  static String _buildTitle(
    List<String> tokens,
    String categoryId,
    Set<String> skip,
  ) {
    final words = <String>[];
    for (final t in tokens) {
      if (skip.contains(t) ||
          _fillers.contains(t) ||
          _numberWords.containsKey(t) ||
          RegExp(r'^\d').hasMatch(t)) {
        continue;
      }
      words.add(t);
      if (words.length == 4) break;
    }
    if (words.isEmpty) return SampleData.categoryById(categoryId).name;
    return words.map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
  }
}
