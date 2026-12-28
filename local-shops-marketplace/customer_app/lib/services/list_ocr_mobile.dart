import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

Future<String> recognizeListText(XFile image) async {
  final lines = <String>[];
  final seen = <String>{};

  for (final script in [
    TextRecognitionScript.devanagiri,
    TextRecognitionScript.latin,
  ]) {
    final recognizer = TextRecognizer(script: script);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(image.path),
      );
      for (final block in result.blocks) {
        for (final line in block.lines) {
          final text = line.text.trim();
          if (text.isNotEmpty && seen.add(text.toLowerCase())) {
            lines.add(text);
          }
        }
      }
    } finally {
      await recognizer.close();
    }
  }

  return lines.join('\n');
}
