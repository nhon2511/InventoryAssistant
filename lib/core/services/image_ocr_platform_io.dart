import 'dart:async';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:smart_wms/core/services/image_ocr_platform_stub.dart' as stub;
import 'package:smart_wms/core/services/image_ocr_service.dart';

bool get supportsImageOcr => Platform.isAndroid;

ImageOcrService createImageOcrService() =>
    supportsImageOcr ? _AndroidImageOcrService() : stub.createImageOcrService();

ImageProvider<Object> imageOcrPreview(String url) => supportsImageOcr
    ? ResizeImage(FileImage(File(url)), width: 900)
    : stub.imageOcrPreview(url);

class _AndroidImageOcrService implements ImageOcrService {
  final _picker = ImagePicker();

  @override
  Future<ImageOcrResult?> pickAndRecognize({
    required OcrProgressCallback onProgress,
  }) async {
    final image = await _picker.pickImage(
      source: ImageSource.gallery,
      requestFullMetadata: false,
    );
    if (image == null) return null;

    try {
      final recognizer = TextRecognizer(); // Bundled Latin model.
      try {
        onProgress('recognizing text', 0);
        final result = await recognizer.processImage(
          InputImage.fromFilePath(image.path),
        );
        return ImageOcrResult(previewUrl: image.path, text: result.text);
      } finally {
        await recognizer.close();
      }
    } on Object {
      await _removePickerCopy(image.path);
      rethrow;
    }
  }

  @override
  void revokePreview(String previewUrl) {
    unawaited(imageOcrPreview(previewUrl).evict());
    unawaited(_removePickerCopy(previewUrl));
  }

  Future<void> _removePickerCopy(String path) async {
    try {
      final cache = await (await getTemporaryDirectory())
          .resolveSymbolicLinks();
      final file = File(await File(path).resolveSymbolicLinks());
      // A gallery provider may supply a path. Only remove our app's cache copy.
      if (!file.path.startsWith('$cache${Platform.pathSeparator}')) return;
      await file.delete();
      // The picker puts the gallery copy in its own cache subdirectory.
      if (file.parent.parent.path == cache) {
        await file.parent.delete();
      }
    } on Exception {
      // Cache cleanup is best-effort when the file or directory is unavailable.
    }
  }
}
