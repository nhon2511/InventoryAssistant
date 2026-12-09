import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:image/image.dart' as img;
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/core/utils/typedefs.dart';
import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';
import 'package:smart_wms/features/inventory/domain/usecases/read_inventory_usecase.dart';
import 'package:smart_wms/features/labels/presentation/services/label_png_exporter.dart';
import 'package:zxing2/qrcode.dart';

class _CollisionPreviewRepo extends PreviewRepository {
  @override
  FutureEither<Product> getProductByBarcode(String barcode) {
    if (barcode == 'COLLIDE-01') {
      return Future.value(Right(products.first));
    }
    return super.getProductByBarcode(barcode);
  }

  @override
  FutureEither<Location> getLocationByBarcode(String barcode) {
    if (barcode == 'COLLIDE-01') {
      return Future.value(Right(locations.first));
    }
    return super.getLocationByBarcode(barcode);
  }
}

String decodeQrPngBytes(Uint8List pngBytes) {
  final decoded = img.decodePng(pngBytes);
  if (decoded == null) {
    throw StateError('Failed to decode PNG bytes');
  }
  final pixels = Int32List(decoded.width * decoded.height);
  var idx = 0;
  for (var y = 0; y < decoded.height; y++) {
    for (var x = 0; x < decoded.width; x++) {
      final p = decoded.getPixel(x, y);
      pixels[idx++] = (p.r.toInt() << 16) | (p.g.toInt() << 8) | p.b.toInt();
    }
  }
  final source = RGBLuminanceSource(decoded.width, decoded.height, pixels);
  final bitmap = BinaryBitmap(HybridBinarizer(source));
  return QRCodeReader().decode(bitmap).text;
}

void main() {
  const exporter = LabelPngExporter();

  group('QR round-trip with independent ZXing decoder (TASK-QR-19)', () {
    test('decodes product, location, numeric, alphanumeric, and leading-zero QRs identically', () async {
      final repo = PreviewRepository();
      addTearDown(repo.dispose);
      final lookup = ReadInventoryUseCase(repo);

      await repo.saveProduct(
        const Product(
          id: '',
          sku: 'INT-001',
          barcode: 'PRD-20261209-AB12CD',
          name: 'Sản phẩm mã nội bộ',
          unit: 'hộp',
          minSafetyStock: 5,
        ),
      );
      await repo.saveProduct(
        const Product(
          id: '',
          sku: 'EAN-001',
          barcode: '8934563118020',
          name: 'Sản phẩm EAN-13',
          unit: 'thùng',
          minSafetyStock: 10,
        ),
      );
      await repo.saveProduct(
        const Product(
          id: '',
          sku: 'ZERO-001',
          barcode: '000123456789',
          name: 'Sản phẩm số 0 đầu',
          unit: 'cái',
          minSafetyStock: 1,
        ),
      );
      await repo.saveProduct(
        const Product(
          id: '',
          sku: 'EAN-ZERO',
          barcode: '0012345678905',
          name: 'EAN-13 số 0 đầu',
          unit: 'cái',
          minSafetyStock: 1,
        ),
      );
      await repo.saveProduct(
        const Product(
          id: '',
          sku: 'SKU-MIX',
          barcode: 'SKU-WH01-A99',
          name: 'Sản phẩm chữ và số',
          unit: 'cái',
          minSafetyStock: 2,
        ),
      );

      final payloads = [
        '893000000001',
        'PRD-20261209-AB12CD',
        '8934563118020',
        '000123456789',
        '0012345678905',
        'SKU-WH01-A99',
        'LOC-A010101',
      ];

      for (final original in payloads) {
        final pngBytes = await exporter.renderQrPng(original);
        final decodedPayload = decodeQrPngBytes(pngBytes);
        expect(decodedPayload, original);

        final outcome = await lookup.lookupAny(decodedPayload);
        if (original.startsWith('LOC-')) {
          expect(outcome, isA<BarcodeLookupLocation>());
          expect(
            (outcome as BarcodeLookupLocation).location.locationBarcode,
            original,
          );
        } else {
          expect(outcome, isA<BarcodeLookupProduct>());
          expect((outcome as BarcodeLookupProduct).product.barcode, original);
        }
      }
    });

    test(
      'handles non-existent, empty, oversized, and ambiguous colliding codes',
      () async {
        final repo = _CollisionPreviewRepo();
        addTearDown(repo.dispose);
        final lookup = ReadInventoryUseCase(repo);

        // Non-existent code decodes cleanly via QR and returns NotFound.
        final missingPng = await exporter.renderQrPng('UNKNOWN-999');
        final decodedMissing = decodeQrPngBytes(missingPng);
        expect(decodedMissing, 'UNKNOWN-999');
        expect(
          await lookup.lookupAny(decodedMissing),
          isA<BarcodeLookupNotFound>(),
        );

        // Colliding code decodes cleanly and is surfaced as Ambiguous (never misidentified).
        final collidePng = await exporter.renderQrPng('COLLIDE-01');
        final decodedCollide = decodeQrPngBytes(collidePng);
        expect(decodedCollide, 'COLLIDE-01');
        expect(
          await lookup.lookupAny(decodedCollide),
          isA<BarcodeLookupAmbiguous>(),
        );

        // Empty & oversized codes are rejected before generating a QR image.
        expect(BarcodeParser.validateQrPayload('   ').isValid, isFalse);
        await expectLater(
          () => exporter.renderQrPng('   '),
          throwsFormatException,
        );
        expect(BarcodeParser.validateQrPayload('X' * 201).isValid, isFalse);
        await expectLater(
          () => exporter.renderQrPng('X' * 201),
          throwsFormatException,
        );
      },
    );

    test('validates 1D barcode PNG generation for EAN-13, EAN-8, Code 128, and invalid checksums', () async {
      for (final valid in [
        '8934563118020',
        '0012345678905',
        '96385074',
        'LOC-A010101',
      ]) {
        final png = await exporter.renderBarcodePng(valid);
        final decoded = img.decodePng(png);
        expect(decoded, isNotNull);
        expect(decoded!.width, 800);
      }

      await expectLater(
        () => exporter.renderBarcodePng('4006381333932'),
        throwsFormatException,
      );
    });
  });
}
