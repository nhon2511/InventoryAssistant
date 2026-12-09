import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

Future<void> saveOrShareLabelFileImpl({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) => Share.shareXFiles([
  XFile.fromData(bytes, name: filename, mimeType: mimeType),
]).timeout(const Duration(seconds: 30));
