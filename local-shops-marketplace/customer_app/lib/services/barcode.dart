import 'package:image_picker/image_picker.dart';

import 'barcode_stub.dart'
    if (dart.library.io) 'barcode_mobile.dart'
    as implementation;

/// The first barcode in a photo, or null when none is found.
/// Throws [UnsupportedError] where scanning isn't available.
Future<String?> readBarcode(XFile image) => implementation.readBarcode(image);
