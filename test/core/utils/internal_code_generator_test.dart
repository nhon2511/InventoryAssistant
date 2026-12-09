import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/core/utils/internal_code_generator.dart';

void main() {
  group('InternalCodeGenerator', () {
    test(
      'generates non-GTIN internal product barcode compatible with Code 128',
      () {
        var seq = 0;
        final code = InternalCodeGenerator.generateProductBarcode(
          sku: 'bh-001',
          now: DateTime.utc(2026, 12, 9),
          randomInt: (max) => (seq++) % max,
        );
        expect(code, startsWith('PRD-BH001-'));
        expect(code.startsWith('893'), isFalse);
        expect(BarcodeParser.canEncodeCode128(code), isTrue);
      },
    );

    test(
      'falls back to UTC date prefix when SKU has no alphanumeric chars',
      () {
        final code = InternalCodeGenerator.generateProductBarcode(
          sku: '---',
          now: DateTime.utc(2026, 12, 9),
          randomInt: (_) => 10,
        );
        expect(code, 'PRD-20261209-AAAAAA');
      },
    );

    test('retries product barcode generation when collision exists', () {
      var calls = 0;
      final code = InternalCodeGenerator.generateProductBarcode(
        sku: 'SKU1',
        existingCodes: {'PRD-SKU1-000000'},
        randomInt: (_) => calls++ < 6 ? 0 : 1,
      );
      expect(code, 'PRD-SKU1-111111');
    });

    test('generates location barcode from hierarchy and deduplicates', () {
      final first = InternalCodeGenerator.generateLocationBarcode(
        zoneCode: 'a',
        aisleCode: '01',
        rackCode: '02',
        binCode: '03',
      );
      expect(first, 'LOC-A-01-02-03');
      expect(BarcodeParser.canEncodeCode128(first), isTrue);

      final second = InternalCodeGenerator.generateLocationBarcode(
        zoneCode: 'a',
        aisleCode: '01',
        rackCode: '02',
        binCode: '03',
        existingCodes: {'LOC-A-01-02-03'},
      );
      expect(second, 'LOC-A-01-02-03-02');
    });
  });
}
