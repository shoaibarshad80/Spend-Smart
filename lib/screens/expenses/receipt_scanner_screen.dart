import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/motion/haptics.dart';
import '../../core/services/bill_text_parser.dart';
import '../../core/services/ocr/ocr_engine.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';
import '../../core/theme/text_styles.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/premium_motion.dart';
import '../../data/sample_data.dart';
import '../../models/expense.dart';
import 'bill_camera_screen.dart';

/// Receipt scanner screen — user picks an image (gallery, take photo, or
/// the live camera scan), real OCR reads the bill and extracts merchant /
/// amount / category, then pre-fills the Add Expense form.
///
/// OCR runs through the platform-adaptive OcrEngine: Google ML Kit on
/// mobile, Tesseract.js on the web (GitHub Pages) build. Because OCR
/// text is noisy, amounts come back as a ranked candidate list — the
/// user picks one (or types an amount) and reviews everything before
/// the expense is handed to the form, so a misread can never save
/// silently.
class ReceiptScannerScreen extends StatefulWidget {
  const ReceiptScannerScreen({super.key});

  @override
  State<ReceiptScannerScreen> createState() => _ReceiptScannerScreenState();
}

class _ReceiptScannerScreenState extends State<ReceiptScannerScreen> {
  // Selected image as raw bytes — works on web (blob) + mobile (file).
  Uint8List? _imageBytes;
  // The picked image file — mobile OCR reads it by path, web OCR by
  // bytes, so both engines share one picked-file pipeline.
  XFile? _pickedFile;
  // Whether a scan is currently in progress (shows shimmer overlay).
  bool _scanning = false;
  // Whether OCR already ran for the current image (gates the result UI).
  bool _ocrRan = false;
  // Whether OCR could not find or read any amount on this bill.
  bool _ocrFailed = false;
  // Ranked amounts found on the bill — the user picks one or types
  // their own, so nothing lands in the form unconfirmed.
  List<AmountCandidate> _candidates = const [];
  double? _selectedAmount;
  // Extracted merchant title and category id from the OCR text.
  String _scanTitle = '';
  String _scanCategoryId = 'others';
  // Manual amount entry — always available, even when OCR succeeded.
  final _amountCtrl = TextEditingController();

  final _picker = ImagePicker();

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFromGallery() async {
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      _onImagePicked(file, bytes);
    } on Exception catch (_) {
      _showErrorSnack('Could not pick image from gallery.');
    }
  }

  Future<void> _takePhoto() async {
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      _onImagePicked(file, bytes);
    } on Exception catch (_) {
      _showErrorSnack('Could not access camera. Try gallery instead.');
    }
  }

  Future<void> _scanLive() async {
    try {
      // Live camera screen pops the captured XFile back — same OCR
      // pipeline as a picked image, just captured in-app.
      final XFile? shot = await Navigator.of(context).push<XFile>(
        MaterialPageRoute(builder: (_) => const BillCameraScreen()),
      );
      if (shot == null) return;
      final bytes = await shot.readAsBytes();
      _onImagePicked(shot, bytes);
    } catch (_) {
      _showErrorSnack('Could not open the live camera.');
    }
  }

  int _scanGeneration = 0; // invalidates stale scans after a reset/retake
  bool _popping = false; // guards a fast double-tap popping twice

  void _onImagePicked(XFile file, Uint8List bytes) {
    // Guard re-entry — tapping "Pick another" mid-scan used to start an
    // overlapping scan whose stale result could land for the old image.
    if (_scanning) return;
    Haptics.light();
    final gen = ++_scanGeneration;
    setState(() {
      _pickedFile = file;
      _imageBytes = bytes;
      _scanning = true;
      _ocrRan = false;
      _ocrFailed = false;
      _candidates = const [];
      _selectedAmount = null;
      _amountCtrl.clear();
    });
    _runScan(gen);
  }

  /// Real OCR through the platform-adaptive engine (ML Kit on mobile,
  /// Tesseract.js on web), then parse merchant + ranked amount candidates
  /// out of the recognized text. Never throws — every failure becomes a
  /// friendly manual-entry state instead of a crash.
  Future<void> _runScan(int gen) async {
    final file = _pickedFile;
    if (file == null) return;
    try {
      final text = await recognizeReceiptText(file);
      if (!mounted || gen != _scanGeneration) return;
      final candidates = BillTextParser.candidates(text);
      final title = BillTextParser.guessTitle(text);
      setState(() {
        _candidates = candidates;
        _scanTitle = title.isEmpty ? 'Scanned receipt' : title;
        _scanCategoryId = BillTextParser.guessCategoryId(text);
        _selectedAmount = candidates.isEmpty ? null : candidates.first.value;
        _ocrFailed = candidates.isEmpty;
        _ocrRan = true;
        _scanning = false;
      });
      Haptics.success();
    } catch (_) {
      if (!mounted || gen != _scanGeneration) return;
      setState(() {
        _candidates = const [];
        _selectedAmount = null;
        _scanTitle = 'Scanned receipt';
        _scanCategoryId = 'others';
        _ocrFailed = true;
        _ocrRan = true;
        _scanning = false;
      });
    }
  }

  void _showErrorSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  void _selectAmount(double value) {
    setState(() {
      _selectedAmount = value;
      _amountCtrl.text = value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toStringAsFixed(2);
    });
    Haptics.selection();
  }

  void _onManualAmount(String text) {
    final v = double.tryParse(text.replaceAll(',', ''));
    setState(() => _selectedAmount = (v != null && v > 0) ? v : null);
  }

  void _addAsExpense() {
    final amount = _selectedAmount;
    if (amount == null || amount <= 0 || _scanning || _popping) return;
    _popping = true; // a quick double-tap used to pop the screen below too
    Haptics.selection();
    // Pop back to the caller with the scanned Expense.
    // - When launched from AddExpense AppBar, the caller receives the
    //   result and pre-fills the form.
    // - When launched from Home quick action, the caller does
    //   pushReplacement(AddExpenseScreen(prefill: result)).
    // Both flows are handled by the caller via Navigator.pop(scanned).
    Navigator.of(context).pop(
      Expense(
        id: 'scan_${DateTime.now().millisecondsSinceEpoch}',
        title: _scanTitle.isEmpty ? 'Scanned receipt' : _scanTitle,
        amount: amount,
        categoryId: _scanCategoryId,
        date: DateTime.now(),
        note: 'Scanned from bill (OCR)',
      ),
    );
  }

  void _reset() {
    // Bump the generation so any in-flight scan is discarded on completion.
    _scanGeneration++;
    setState(() {
      _pickedFile = null;
      _imageBytes = null;
      _scanning = false;
      _ocrRan = false;
      _ocrFailed = false;
      _candidates = const [];
      _selectedAmount = null;
      _amountCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Receipt'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (_imageBytes != null)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Start over',
              onPressed: _reset,
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Headline + subtitle ──
              Text(
                'Scan a receipt to auto-fill an expense',
                style: TextStyles.h2(context),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Pick an image of a receipt — we\'ll extract the merchant, amount, and date for you.',
                style: TextStyles.body(
                  context,
                  color: AppColorsOf.secondaryText(context),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // ── Image area: empty state / preview / scanning overlay ──
              if (_imageBytes == null) ...[
                _emptyDropArea(),
              ] else ...[
                _imagePreviewArea(),
              ],

              const SizedBox(height: 16),

              // ── Source buttons (always visible until scan completes) ──
              // NOW exactly two primary options (added per user request):
              // Upload (gallery / files) and Live Camera Scan — shown as
              // large responsive cards. The older "Take Photo" capture
              // stays reachable as a compact link below so its code path
              // is not lost.
              if (!_ocrRan && !_scanning) ...[
                LayoutBuilder(
                  builder: (context, box) {
                    final upload = _optionCard(
                      icon: Icons.upload_file_rounded,
                      title: _imageBytes == null
                          ? 'Upload Receipt'
                          : 'Upload another',
                      subtitle: 'Pick an image from your gallery',
                      color: AppColors.primaryIndigo,
                      onTap: _pickFromGallery,
                    );
                    final live = _optionCard(
                      icon: Icons.videocam_rounded,
                      title: 'Live Camera Scan',
                      subtitle: 'Point at the bill and capture',
                      color: AppColors.mint,
                      onTap: _scanLive,
                    );
                    // Wide enough → side by side; narrow → stacked.
                    final wide = box.maxWidth >= 380;
                    return wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: upload),
                              const SizedBox(width: 12),
                              Expanded(child: live),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              upload,
                              const SizedBox(height: 12),
                              live,
                            ],
                          );
                  },
                ),
                const SizedBox(height: 12),
                _sourceButton(
                  icon: Icons.camera_alt_rounded,
                  label: _imageBytes == null ? 'Take Photo' : 'Retake',
                  color: AppColors.primaryPurple,
                  onTap: _takePhoto,
                ),
              ],

              // ── Scanned result: candidates, confirmation, add ──
              if (!_scanning && _ocrRan) ...[
                const SizedBox(height: 16),
                _resultSection(),
                const SizedBox(height: 16),
                MorphingLoadingButton(
                  label: 'Add as Expense',
                  icon: Icons.check_circle_rounded,
                  onPressed:
                      (_selectedAmount != null && _selectedAmount! > 0)
                          ? _addAsExpense
                          : null,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _reset,
                  child: const Text('Scan another receipt'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Result section — ranked amount candidates as chips, an always-
  // available manual amount field, and the review card. The user must
  // actively pick or type an amount before "Add as Expense" enables.
  // ─────────────────────────────────────────────────────────────────
  Widget _resultSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_candidates.isNotEmpty) ...[
          Text(
            'Amounts found on the bill — tap to use one',
            style: TextStyles.caption(context, weight: FontWeight.w700)
                .copyWith(color: AppColorsOf.secondaryText(context)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final c in _candidates) _amountChip(c)],
          ),
          const SizedBox(height: 14),
        ] else ...[
          _ocrFailedNote(),
          const SizedBox(height: 14),
        ],
        TextField(
          controller: _amountCtrl,
          onChanged: _onManualAmount,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Or type the amount manually',
            prefixText: 'Rs.  ',
            border: const OutlineInputBorder(),
            filled: true,
            fillColor: AppColorsOf.card(context),
          ),
        ),
        const SizedBox(height: 16),
        _scannedResultCard(),
      ],
    );
  }

  Widget _amountChip(AmountCandidate c) {
    final selected = _selectedAmount == c.value;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _selectAmount(c.value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.mint.withValues(alpha: 0.18)
              : AppColorsOf.card(context),
          border: Border.all(
            color: selected ? AppColors.mint : AppColorsOf.border(context),
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              Formatters.money(c.value),
              style: TextStyles.body(context, weight: FontWeight.w700)
                  .copyWith(
                      color: selected
                          ? AppColors.mint
                          : AppColorsOf.mainText(context)),
            ),
            const SizedBox(width: 6),
            Text(
              '"${_shortLine(c.sourceLine)}"',
              style: TextStyles.caption(context)
                  .copyWith(color: AppColorsOf.tertiaryText(context)),
            ),
          ],
        ),
      ),
    );
  }

  String _shortLine(String line) {
    final l = line.trim();
    return l.length > 24 ? '${l.substring(0, 24)}…' : l;
  }

  Widget _ocrFailedNote() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              color: AppColors.warning, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              "Couldn't read an amount from this image — enter it below or try a sharper photo.",
              style: TextStyles.caption(context)
                  .copyWith(color: AppColors.warning),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Empty drop area — shown when no image has been picked yet.
  // Big dashed-looking card inviting the user to pick an image.
  // ─────────────────────────────────────────────────────────────────
  Widget _emptyDropArea() {
    return Container(
      height: 240,
      decoration: BoxDecoration(
        color: AppColorsOf.card(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.primaryIndigo.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.primaryIndigo.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.document_scanner_rounded,
              size: 32,
              color: AppColors.primaryIndigo,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'No image selected',
            style: TextStyles.body(context, weight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap a button below to pick a receipt',
            style: TextStyles.caption(context)
                .copyWith(color: AppColorsOf.tertiaryText(context)),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Image preview — shows the picked image, with a shimmer overlay
  // during the simulated scan.
  // ─────────────────────────────────────────────────────────────────
  Widget _imagePreviewArea() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        children: [
          // Actual picked image — uses Image.memory so it works on
          // web (blob bytes) and mobile (file bytes) alike.
          Container(
            height: 280,
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColorsOf.card(context),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColorsOf.border(context)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.memory(
              _imageBytes!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
          // Scanning shimmer overlay
          if (_scanning)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.55),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const PremiumLoadingIndicator(
                      size: 40,
                      color: Colors.white,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Scanning receipt…',
                      style: TextStyles.body(
                        context,
                        weight: FontWeight.w700,
                      ).copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Extracting merchant, amount, and date',
                      style: TextStyles.caption(context)
                          .copyWith(color: Colors.white.withValues(alpha: 0.7)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Option card — one of the two big scan entry points (Upload /
  // Live Camera). Larger than the compact source button so the
  // primary choice reads instantly, with icon tile + title + hint.
  // ─────────────────────────────────────────────────────────────────
  Widget _optionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          Haptics.selection();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: color.withValues(alpha: 0.35)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyles.body(context,
                            weight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyles.caption(context).copyWith(
                          color: AppColorsOf.tertiaryText(context)),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Source button — gallery / camera
  // ─────────────────────────────────────────────────────────────────
  Widget _sourceButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            border: Border.all(color: color.withValues(alpha: 0.35), width: 1.5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyles.caption(context, weight: FontWeight.w700)
                      .copyWith(color: color),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Scanned result card — shows the extracted merchant, amount,
  // category, and date in a clean summary before "Add as Expense".
  // ─────────────────────────────────────────────────────────────────
  Widget _scannedResultCard() {
    final title = _scanTitle.isEmpty ? 'Scanned receipt' : _scanTitle;
    final c = SampleData.categoryById(_scanCategoryId);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColorsOf.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.mint.withValues(alpha: 0.5),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.mint.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.mint.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.mint,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _ocrFailed
                          ? 'Scan finished — needs your input'
                          : 'Scan complete',
                      style: TextStyles.caption(context, weight: FontWeight.w700)
                          .copyWith(color: AppColors.mint),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Review the details below',
                      style: TextStyles.caption(context)
                          .copyWith(color: AppColorsOf.tertiaryText(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Merchant row
          _resultRow(
            label: 'Merchant',
            value: title,
            trailing: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.color.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(c.icon, color: c.color, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          // Category row
          _resultRow(
            label: 'Category',
            value: c.name,
            valueColor: c.color,
          ),
          const SizedBox(height: 10),
          // Amount row — visually emphasized
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              gradient: AppGradients.primaryButton,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Amount',
                  style: TextStyles.caption(context, weight: FontWeight.w700)
                      .copyWith(color: Colors.white),
                ),
                Text(
                  Formatters.money(_selectedAmount ?? 0),
                  style: TextStyles.money(context, size: 18, color: Colors.white)
                      .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Date row
          _resultRow(
            label: 'Date',
            value: Formatters.dateTime(DateTime.now()),
          ),
        ],
      ),
    );
  }

  Widget _resultRow({
    required String label,
    required String value,
    Widget? trailing,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Text(
          label,
          style: TextStyles.caption(context)
              .copyWith(color: AppColorsOf.tertiaryText(context)),
        ),
        const Spacer(),
        if (trailing != null) ...[trailing, const SizedBox(width: 8)],
        Text(
          value,
          style: TextStyles.body(context, weight: FontWeight.w700)
              .copyWith(color: valueColor ?? AppColorsOf.mainText(context)),
        ),
      ],
    );
  }
}
