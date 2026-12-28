import 'package:image_picker/image_picker.dart';

import 'list_ocr_stub.dart'
    if (dart.library.io) 'list_ocr_mobile.dart'
    as implementation;

Future<String> recognizeListText(XFile image) =>
    implementation.recognizeListText(image);
