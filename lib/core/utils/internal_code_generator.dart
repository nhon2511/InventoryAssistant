import 'dart:math';

/// Generates stable, unique internal identifiers for products and locations
/// without forging commercial GTIN/EAN prefixes.
class InternalCodeGenerator {
  const InternalCodeGenerator._();

  static final Random _defaultRandom = Random.secure();

  /// Generates a unique internal product barcode compatible with QR and Code 128.
  ///
  /// Uses a non-GTIN `PRD-` prefix so internal codes are never confused with
  /// commercial EAN/UPC barcodes.
  static String generateProductBarcode({
    String? sku,
    Set<String> existingCodes = const {},
    DateTime? now,
    int Function(int max)? randomInt,
  }) {
    final nextInt = randomInt ?? _defaultRandom.nextInt;
    final cleanSku = _sanitizeSegment(sku ?? '', maxLength: 16);
    final stamp = now ?? DateTime.now().toUtc();
    final datePart =
        '${stamp.year.toString().padLeft(4, '0')}'
        '${stamp.month.toString().padLeft(2, '0')}'
        '${stamp.day.toString().padLeft(2, '0')}';
    final prefix = cleanSku.isNotEmpty ? 'PRD-$cleanSku' : 'PRD-$datePart';

    for (var attempt = 0; attempt < 64; attempt++) {
      final suffix = _randomHex(6, nextInt);
      final candidate = '$prefix-$suffix';
      if (!existingCodes.contains(candidate)) {
        return candidate;
      }
    }
    return '$prefix-${stamp.microsecondsSinceEpoch.toRadixString(36).toUpperCase()}';
  }

  /// Generates a deterministic-first internal location barcode from warehouse
  /// hierarchy segments (`LOC-<ZONE>-<AISLE>-<RACK>-<BIN>`), appending a
  /// numeric suffix if a collision exists in [existingCodes].
  static String generateLocationBarcode({
    required String zoneCode,
    required String aisleCode,
    required String rackCode,
    required String binCode,
    Set<String> existingCodes = const {},
  }) {
    final segments = [
      _sanitizeSegment(zoneCode, maxLength: 16),
      _sanitizeSegment(aisleCode, maxLength: 16),
      _sanitizeSegment(rackCode, maxLength: 16),
      _sanitizeSegment(binCode, maxLength: 16),
    ].map((segment) => segment.isEmpty ? 'X' : segment).toList();

    final base = 'LOC-${segments.join('-')}';
    final boundedBase = base.length > 90 ? base.substring(0, 90) : base;
    if (!existingCodes.contains(boundedBase)) {
      return boundedBase;
    }

    var index = 2;
    while (true) {
      final suffix = '-${index.toString().padLeft(2, '0')}';
      final candidate = '$boundedBase$suffix';
      if (!existingCodes.contains(candidate)) {
        return candidate;
      }
      index++;
    }
  }

  static String _sanitizeSegment(String value, {required int maxLength}) {
    final cleaned = value
        .trim()
        .toUpperCase()
        .replaceAll(RegExp('[^A-Z0-9]+'), '')
        .trim();
    if (cleaned.length <= maxLength) {
      return cleaned;
    }
    return cleaned.substring(0, maxLength);
  }

  static String _randomHex(int length, int Function(int max) nextInt) {
    const chars = '0123456789ABCDEF';
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(chars[nextInt(chars.length)]);
    }
    return buffer.toString();
  }
}
