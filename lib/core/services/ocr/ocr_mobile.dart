import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

/// Mobile OCR backed by Google ML Kit's on-device Latin text recognizer.
/// Runs entirely offline once the model is on the device — no network,
/// no API key, and results come back fast enough for live scanning.
Future<String> recognizeReceiptText(XFile image) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final input = await InputImage.fromFilePath(image.path);
    final result = await recognizer.processImage(input);
    return result.text;
  } finally {
    // The recognizer holds native resources — always release it.
    await recognizer.close();
  }
}
