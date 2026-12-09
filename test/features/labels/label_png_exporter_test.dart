import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';
import 'package:smart_wms/features/labels/presentation/services/label_png_exporter.dart';

void main() {
  const exporter = LabelPngExporter();

  group('LabelItem & LabelPngExporter', () {
    test('builds clean filenames and preserves product/location metadata', () {
      const product = Product(
        id: 'p-1',
        sku: 'BH-001',
        barcode: '000893000001',
        name: 'Găng tay bảo hộ',
        unit: 'đôi',
        minSafetyStock: 20,
      );
      const location = Location(
        id: 'l-1',
        zoneCode: 'A',
        aisleCode: '01',
        rackCode: '01',
        binCode: '01',
        locationBarcode: 'LOC-A010101',
        maxCapacityKg: 500,
      );

      final productLabel = LabelItem.fromProduct(product);
      final locationLabel = LabelItem.fromLocation(location);

      expect(productLabel.code, '000893000001');
      expect(locationLabel.code, 'LOC-A010101');
      expect(locationLabel.hierarchyLines, hasLength(4));
      expect(
        LabelPngExporter.buildFilename(item: productLabel, isQr: true),
        'qr_product_BH-001_000893000001.png',
      );
      expect(
        LabelPngExporter.buildFilename(item: locationLabel, isQr: false),
        'barcode_location_LOC-A010101.png',
      );
    });

    test(
      'renderQrPng produces valid PNG with preserved white quiet zone',
      () async {
        final bytes = await exporter.renderQrPng(
          '000123456789',
          sizePx: 400,
          quietZonePx: 32,
        );

        expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
        final decoded = img.decodePng(bytes);
        expect(decoded, isNotNull);
        expect(decoded!.width, 400);
        expect(decoded.height, 400);

        // Corner & quiet-zone pixels must remain pure white.
        final corner = decoded.getPixel(4, 4);
        expect(corner.r, 255);
        expect(corner.g, 255);
        expect(corner.b, 255);

        // At least some dark QR modules must exist in the interior.
        var darkPixels = 0;
        for (var y = 40; y < 360; y += 8) {
          for (var x = 40; x < 360; x += 8) {
            if (decoded.getPixel(x, y).r < 50) {
              darkPixels++;
            }
          }
        }
        expect(darkPixels, greaterThan(20));
      },
    );

    test(
      'renderBarcodePng renders valid Code 128 and rejects bad EAN-13',
      () async {
        final bytes = await exporter.renderBarcodePng(
          'LOC-A010101',
          widthPx: 600,
          heightPx: 240,
        );
        final decoded = img.decodePng(bytes);
        expect(decoded, isNotNull);
        expect(decoded!.width, 600);
        expect(decoded.height, 240);

        await expectLater(
          () => exporter.renderBarcodePng(
            '4006381333932',
            forcedSymbology: LabelBarcodeSymbology.ean13,
          ),
          throwsFormatException,
        );
        await expectLater(
          () => exporter.renderQrPng('   '),
          throwsFormatException,
        );
      },
    );
  });
}
