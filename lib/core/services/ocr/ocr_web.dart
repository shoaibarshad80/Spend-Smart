import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Web OCR backed by Tesseract.js. The engine script is loaded from the
/// CDN by web/index.html; its worker and English language data download
/// lazily on the first scan, so nothing extra ships inside the Flutter
/// bundle and the app still boots fast offline.

/// The global Tesseract object injected by the CDN script.
@JS('Tesseract')
external JSAny? get _tesseractEngine;

/// Tesseract.recognize(image, lang, options) → Promise<RecognizeResult>
@JS('Tesseract.recognize')
external JSPromise<JSObject> _tesseractRecognize(
  JSAny? image,
  JSString lang,
  JSAny? options,
);

Future<String> recognizeReceiptText(XFile image) async {
  final engine = _tesseractEngine;
  if (engine == null) {
    // CDN script blocked or failed to load — tell the user instead of
    // throwing an unreadable JS error.
    throw StateError('OCR engine not loaded');
  }
  final bytes = await image.readAsBytes();
  final dataUrl = 'data:${_mimeOf(bytes)};base64,${base64Encode(bytes)}';
  final result = await _tesseractRecognize(dataUrl.toJS, 'eng'.toJS, null)
      .toDart
      .timeout(
        const Duration(seconds: 45),
        onTimeout: () => throw StateError('OCR timed out'),
      );
  final data = result.getProperty<JSObject>('data'.toJS);
  final text = data.getProperty<JSString>('text'.toJS).toDart;
  return text;
}

/// Data URLs need the right mime or some browsers refuse to decode the
/// image — sniff the magic bytes instead of trusting the file name.
String _mimeOf(Uint8List bytes) {
  if (bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
    return 'image/jpeg';
  }
  if (bytes.length > 4 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'image/png';
  }
  return 'image/jpeg';
}
