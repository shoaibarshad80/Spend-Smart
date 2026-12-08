/// One amount candidate read from a bill, with a confidence score and
/// the source line it came from so the user can see what matched.
class AmountCandidate {
  final double value;
  final String sourceLine;
  final int score;

  const AmountCandidate({
    required this.value,
    required this.sourceLine,
    required this.score,
  });
}

/// Extracts amount candidates from raw OCR text of a receipt or bill.
///
/// Receipt OCR is noisy — totals sit next to taxes, quantities, dates
/// and card numbers — so instead of trusting a single number this
/// returns a ranked list. The scanner UI lets the user pick one (or
/// type an amount by hand) before anything is saved, which is what
/// keeps a misread receipt from silently turning into a wrong expense.
class BillTextParser {
  BillTextParser._();

  // Upper sanity cap for a single line item — anything bigger is noise.
  static const double _maxAmount = 5000000;

  // Lines containing any of these are ignored entirely: they describe
  // taxes, payment metadata or shop noise, never the total.
  static const _badLineWords = <String>[
    'tax',
    'gst',
    'vat',
    'discount',
    'change',
    'cash',
    'card',
    'paid by',
    'qty',
    'quantity',
    'item',
    'rate',
    'serial',
    'invoice no',
    'customer',
    'waiter',
    'table',
    'phone',
    'www',
    'thank',
    'order no',
    'token',
  ];

  // Line prefixes that strongly indicate the final amount.
  static const _strongTotalWords = <String>[
    'grand total',
    'net payable',
    'net amount',
    'amount due',
    'total due',
    'balance due',
    'total payable',
    'amount payable',
    'total amount',
  ];

  // Looser total hints (word-boundary matched).
  static const _totalWords = <String>['total', 'payable', 'due', 'amount'];

  // Currency markers — a number next to one of these is much more
  // likely to be money than, say, a table number.
  static const _currencyMarkers = <String>[
    'rs',
    'pkr',
    'rupee',
    'rupees',
    '/-',
    '₨',
    '\$',
  ];

  // Merchant → category hints, applied to the OCR text so the parsed
  // expense lands in the right category without extra taps.
  static const _merchantHints = <String, String>{
    'kfc': 'food',
    'mcdonald': 'food',
    'subway': 'food',
    'pizza': 'food',
    'canteen': 'food',
    'cafe': 'food',
    'coffee': 'food',
    'kitchen': 'food',
    'bakery': 'food',
    'burger': 'food',
    'chicken': 'food',
    'uber': 'transport',
    'careem': 'transport',
    'bykea': 'transport',
    'daewoo': 'transport',
    'petrol': 'transport',
    'fuel': 'transport',
    'shell': 'transport',
    'metro bus': 'transport',
    'imtiaz': 'groceries',
    'carrefour': 'groceries',
    'naheed': 'groceries',
    'alfatah': 'groceries',
    'al-fatah': 'groceries',
    'mart': 'groceries',
    'supermarket': 'groceries',
    'grocery': 'groceries',
    'store': 'groceries',
    'k-electric': 'bills',
    'ssgc': 'bills',
    'electric': 'bills',
    'gas bill': 'bills',
    'water board': 'bills',
    'sui': 'bills',
    'nayatel': 'internet',
    'ptcl': 'internet',
    'transworld': 'internet',
    'stormfiber': 'internet',
    'fiber': 'internet',
    'netflix': 'entertainment',
    'cinepax': 'entertainment',
    'cinema': 'entertainment',
    'arena': 'entertainment',
    'daraz': 'shopping',
    'servis': 'shopping',
    'staples': 'shopping',
    'outfitters': 'shopping',
  };

  // Words that mark a header/noise line — skipped when picking a title.
  static const _skipTitleWords = <String>[
    'total',
    'tax',
    'receipt',
    'invoice',
    'bill',
    'date',
    'time',
    'cash',
    'card',
    'change',
    'customer',
    'table',
    'amount',
    'address',
    'phone',
    'www',
    'gst',
    'vat',
    'order',
    'qty',
    'thank',
    'welcome',
    'server',
    'guest',
    'token',
    'fbr',
    'prc',
    'pos',
  ];

  /// Ranked amount candidates, best first. Falls back to the largest
  /// sane numbers seen when nothing scored (better than returning
  /// nothing — the user still gets a starting point to correct).
  static List<AmountCandidate> candidates(String rawText) {
    final found = <double, AmountCandidate>{};
    for (final line0 in rawText.split('\n')) {
      final line = line0.toLowerCase().trim();
      if (line.length < 2) continue;
      if (_badLineWords.any(line.contains)) continue;
      // Date-like lines (2026-12-08, 08/12/2026) are never amounts.
      if (RegExp(r'\d{1,4}[-/.]\d{1,2}[-/.]\d{2,4}').hasMatch(line)) continue;
      if (line.contains('%')) continue;

      var score = 0;
      if (_strongTotalWords.any(line.contains)) {
        score += 100;
      } else if (RegExp(r'\b(?:total|payable|due|amount)\b').hasMatch(line)) {
        score += 70;
      }
      if (_currencyMarkers.any(line.contains)) score += 30;

      for (final m in RegExp(
        r'\d{1,8}(?:,\d{3})*(?:\.\d{1,2})?',
      ).allMatches(line)) {
        final raw = m.group(0)!;
        final v = double.tryParse(raw.replaceAll(',', ''));
        if (v == null || v < 1 || v > _maxAmount) continue;
        final s = score + (raw.contains('.') ? 5 : 0);
        final existing = found[v];
        if (existing == null || s > existing.score) {
          found[v] = AmountCandidate(
            value: v,
            sourceLine: line0.trim(),
            score: s,
          );
        }
      }
    }

    final scored = found.values.where((c) => c.score > 0).toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        // Same score → the bigger amount is more likely to be the total
        // (subtotal vs grand total share the same prefix words).
        return byScore != 0 ? byScore : b.value.compareTo(a.value);
      });
    if (scored.isNotEmpty) return scored.take(6).toList();

    final fallback = found.values.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return fallback.take(3).toList();
  }

  /// Best guess for the merchant/title: the first clean line with
  /// letters that is not a header keyword.
  static String guessTitle(String rawText) {
    for (final line0 in rawText.split('\n')) {
      final line = line0.trim();
      if (line.length < 3 || line.length > 40) continue;
      final lower = line.toLowerCase();
      if (RegExp(r'^[\d\s./-]+$').hasMatch(lower)) continue;
      if (!RegExp(r'[a-z]').hasMatch(lower)) continue;
      if (_skipTitleWords.any(lower.contains)) continue;
      return line;
    }
    return '';
  }

  /// Category from merchant keywords found anywhere in the OCR text.
  static String guessCategoryId(String rawText) {
    final text = rawText.toLowerCase();
    for (final entry in _merchantHints.entries) {
      if (text.contains(entry.key.toLowerCase())) return entry.value;
    }
    return 'others';
  }
}
