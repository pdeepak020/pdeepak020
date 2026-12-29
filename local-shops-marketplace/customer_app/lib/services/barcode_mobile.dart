import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:image_picker/image_picker.dart';

Future<String?> readBarcode(XFile image) async {
  final scanner = BarcodeScanner();
  try {
    final codes = await scanner.processImage(
      InputImage.fromFilePath(image.path),
    );
    return codes.map((code) => code.rawValue).nonNulls.firstOrNull;
  } finally {
    await scanner.close();
  }
}
