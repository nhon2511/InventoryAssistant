import 'package:flutter/painting.dart';
import 'package:smart_wms/core/services/image_ocr_service.dart';

const supportsImageOcr = false;

ImageProvider<Object> imageOcrPreview(String url) => NetworkImage(url);

ImageOcrService createImageOcrService() => _UnsupportedImageOcrService();

class _UnsupportedImageOcrService implements ImageOcrService {
  @override
  Future<ImageOcrResult?> pickAndRecognize({
    required OcrProgressCallback onProgress,
  }) => Future.error(
    UnsupportedError('Image OCR is unavailable on this platform.'),
  );

  @override
  void revokePreview(String previewUrl) {}
}
