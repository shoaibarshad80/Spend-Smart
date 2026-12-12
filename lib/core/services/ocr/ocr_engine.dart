/// Platform-adaptive OCR facade used by the receipt scanner.
///
/// - Mobile (Android/iOS): Google ML Kit on-device text recognition.
/// - Web (GitHub Pages build): Tesseract.js engine loaded from CDN.
///
/// The conditional export keeps dart:io-only code out of the web bundle
/// and dart:js_interop code out of native bundles, so both release
/// builds compile cleanly against the same call site.
library;
export 'ocr_stub.dart'
    if (dart.library.io) 'ocr_mobile.dart'
    if (dart.library.html) 'ocr_web.dart';
