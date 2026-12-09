import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';

enum LabelEntityType { product, location }

enum LabelCodeMode { both, qrOnly, barcodeOnly }

enum LabelPaperFormat { standardSingle, a4Grid, thermal100x150 }

/// Immutable label metadata derived from a [Product] or [Location].
///
/// The [code] field strictly holds the immutable identifier (`product.barcode`
/// or `location.locationBarcode`) and never embeds dynamic stock quantities.
class LabelItem {
  const LabelItem({
    required this.entityType,
    required this.title,
    required this.code,
    required this.subtitle,
    required this.fileSlug,
    this.secondaryLine,
    this.hierarchyLines = const [],
  });

  factory LabelItem.fromProduct(Product product) => LabelItem(
    entityType: LabelEntityType.product,
    title: product.name,
    code: product.barcode.trim(),
    subtitle: 'SKU: ${product.sku} · ĐVT: ${product.unit}',
    secondaryLine: product.description,
    fileSlug: _slugify('product_${product.sku}_${product.barcode}'),
  );

  factory LabelItem.fromLocation(Location location) => LabelItem(
    entityType: LabelEntityType.location,
    title: location.displayLabel,
    code: location.locationBarcode.trim(),
    subtitle:
        'Khu ${location.zoneCode} · Dãy ${location.aisleCode} · Kệ ${location.rackCode} · Ô ${location.binCode}',
    secondaryLine: location.maxCapacityKg == null
        ? null
        : 'Tải trọng tối đa: ${location.maxCapacityKg} kg',
    hierarchyLines: [
      'Khu: ${location.zoneCode}',
      'Dãy: ${location.aisleCode}',
      'Kệ: ${location.rackCode}',
      'Ô: ${location.binCode}',
    ],
    fileSlug: _slugify('location_${location.locationBarcode}'),
  );

  final LabelEntityType entityType;
  final String title;
  final String code;
  final String subtitle;
  final String? secondaryLine;
  final List<String> hierarchyLines;
  final String fileSlug;

  static String _slugify(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9\-_]+'), '_')
        .replaceAll(RegExp('_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'label' : cleaned;
  }
}

/// Entry in a batch label print job specifying copy count.
class BatchLabelEntry {
  const BatchLabelEntry({required this.item, this.copies = 1})
    : assert(copies >= 1, 'copies must be at least 1');

  final LabelItem item;
  final int copies;

  BatchLabelEntry copyWith({LabelItem? item, int? copies}) =>
      BatchLabelEntry(item: item ?? this.item, copies: copies ?? this.copies);
}
