import 'package:image_picker/image_picker.dart';

/// Fallback OCR for platforms with no engine implementation — the
/// scanner surfaces this as a friendly message instead of crashing.
Future<String> recognizeReceiptText(XFile image) async {
  throw UnsupportedError('OCR is not available on this platform');
}
