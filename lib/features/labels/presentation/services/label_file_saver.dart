import 'dart:typed_data';

import 'package:smart_wms/features/labels/presentation/services/label_file_saver_stub.dart'
    if (dart.library.js_interop) 'package:smart_wms/features/labels/presentation/services/label_file_saver_web.dart'
    if (dart.library.io) 'package:smart_wms/features/labels/presentation/services/label_file_saver_io.dart'
    as impl;

Future<void> saveOrShareLabelFile({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) => impl.saveOrShareLabelFileImpl(
  bytes: bytes,
  filename: filename,
  mimeType: mimeType,
);
