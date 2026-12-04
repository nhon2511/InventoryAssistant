import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/utils/ocr_text_extractor.dart';

void main() {
  group('OcrTextExtractor', () {
    group('extractExpiryDate', () {
      test('extracts EXP date from label text', () {
        const text = 'Product ABC\nEXP: 25/12/2027\nLot: L2024A';
        expect(OcrTextExtractor.extractExpiryDate(text), '25/12/2027');
      });

      test('extracts HSD date from label text', () {
        const text = 'HSD: 01/06/2028';
        expect(OcrTextExtractor.extractExpiryDate(text), '01/06/2028');
      });

      test('returns null when no date found', () {
        const text = 'Product ABC without date';
        expect(OcrTextExtractor.extractExpiryDate(text), isNull);
      });

      test('only extracts an explicitly labeled expiry, never NSX or MFG', () {
        const manufacturing = 'NSX: 03/05/2026\nMFG: 04/06/2026\n05/07/2026';
        expect(OcrTextExtractor.extractExpiryDate(manufacturing), isNull);
        expect(
          OcrTextExtractor.extractExpiryDate(
            '$manufacturing\nHạn sử dụng: 29/02/2028',
          ),
          '29/02/2028',
        );
      });

      test(
        'review accepts real calendar dates and rejects rollover and typos',
        () {
          expect(
            OcrTextExtractor.parseExpiryDate('29.02.2028'),
            DateTime.utc(2028, 2, 29),
          );
          for (final invalid in [
            '29/02/2027',
            '31/02/2028',
            '20/1/28',
            '2O/1/2028',
          ]) {
            expect(OcrTextExtractor.parseExpiryDate(invalid), isNull);
          }
        },
      );
    });

    group('extractLotNumber', () {
      test('extracts LOT number', () {
        const text = 'LOT: ABC-123\nEXP: 25/12/2027';
        expect(OcrTextExtractor.extractLotNumber(text), 'ABC-123');
      });

      test('extracts Batch number', () {
        const text = 'BATCH: X2024Y';
        expect(OcrTextExtractor.extractLotNumber(text), 'X2024Y');
      });

      test('returns null when no lot found', () {
        const text = 'Plain text without code';
        expect(OcrTextExtractor.extractLotNumber(text), isNull);
      });

      test('reads Vietnamese labels and keeps complete code tokens', () {
        expect(OcrTextExtractor.extractLotNumber('Số lô:AB-123'), 'AB-123');
        expect(OcrTextExtractor.extractLotNumber('Lot No. XYZ007'), 'XYZ007');
        expect(OcrTextExtractor.extractLotNumber('Lô: ABĐ-123'), isNull);
      });
    });

    group('extractAll', () {
      test('recognizes a value on the line after its label', () {
        final result = OcrTextExtractor.extractAll(
          'NSX: 01/05/2026\nSố lô:\nAB-123\nHSD:\n29/02/2028',
        );
        expect(result, (expiryDate: '29/02/2028', lotNumber: 'AB-123'));
      });

      test('extracts both date and lot', () {
        const text = 'EXP: 15/03/2028\nLOT: L2024-001';
        final result = OcrTextExtractor.extractAll(text);
        expect(result.expiryDate, '15/03/2028');
        expect(result.lotNumber, 'L2024-001');
      });
    });
  });
}
