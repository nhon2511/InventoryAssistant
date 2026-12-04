import 'package:flutter/painting.dart';
import 'package:smart_wms/core/services/image_ocr_platform_stub.dart'
    if (dart.library.io) 'package:smart_wms/core/services/image_ocr_platform_io.dart'
    if (dart.library.js_interop) 'package:smart_wms/core/services/image_ocr_platform_web.dart'
    as platform;

class ImageOcrResult {
  const ImageOcrResult({required this.previewUrl, required this.text});

  final String previewUrl;
  final String text;
}

typedef OcrProgressCallback = void Function(String status, double progress);

abstract interface class ImageOcrService {
  Future<ImageOcrResult?> pickAndRecognize({
    required OcrProgressCallback onProgress,
  });

  void revokePreview(String previewUrl);
}

ImageOcrService createImageOcrService() => platform.createImageOcrService();

bool get supportsImageOcr => platform.supportsImageOcr;

ImageProvider<Object> imageOcrPreview(String url) =>
    platform.imageOcrPreview(url);
