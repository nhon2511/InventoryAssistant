import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/utils/barcode_parser.dart';

void main() {
  group('BarcodeParser', () {
    group('detectFormat', () {
      test('detects EAN-13 format', () {
        expect(
          BarcodeParser.detectFormat('4006381333931'),
          BarcodeFormat.ean13,
        );
      });

      test('detects EAN-8 format', () {
        expect(BarcodeParser.detectFormat('96385074'), BarcodeFormat.ean8);
      });

      test('detects Code128 format', () {
        expect(
          BarcodeParser.detectFormat('ABC-123-XYZ'),
          BarcodeFormat.code128,
        );
      });

      test('defaults to QR code for other formats', () {
        expect(
          BarcodeParser.detectFormat('https://example.com/product/123'),
          BarcodeFormat.qrCode,
        );
      });
    });

    group('isValidEan13', () {
      test('returns true for valid EAN-13', () {
        expect(BarcodeParser.isValidEan13('4006381333931'), isTrue);
      });

      test('returns false for invalid check digit', () {
        expect(BarcodeParser.isValidEan13('4006381333932'), isFalse);
      });

      test('returns false for wrong length', () {
        expect(BarcodeParser.isValidEan13('12345'), isFalse);
      });

      test('returns false for non-numeric', () {
        expect(BarcodeParser.isValidEan13('400638133393A'), isFalse);
      });
    });

    group('isValidEan8', () {
      test('returns true for valid EAN-8', () {
        expect(BarcodeParser.isValidEan8('96385074'), isTrue);
      });

      test('returns false for invalid EAN-8 check digit', () {
        expect(BarcodeParser.isValidEan8('96385075'), isFalse);
      });
    });

    group('validateQrPayload & resolveRenderSymbology', () {
      test(
        'preserves leading zeros and rejects empty/over-length payloads',
        () {
          final ok = BarcodeParser.validateQrPayload('  000123456789  ');
          expect(ok.isValid, isTrue);
          expect(ok.value, '000123456789');

          expect(BarcodeParser.validateQrPayload('   ').isValid, isFalse);
          expect(BarcodeParser.validateQrPayload('A' * 201).isValid, isFalse);
        },
      );

      test('selects strict symbology without rendering bad EAN checksums', () {
        expect(
          BarcodeParser.resolveRenderSymbology('4006381333931'),
          LabelBarcodeSymbology.ean13,
        );
        expect(
          BarcodeParser.resolveRenderSymbology('4006381333932'),
          LabelBarcodeSymbology.unsupported,
        );
        expect(
          BarcodeParser.resolveRenderSymbology('96385074'),
          LabelBarcodeSymbology.ean8,
        );
        expect(
          BarcodeParser.resolveRenderSymbology('96385075'),
          LabelBarcodeSymbology.unsupported,
        );
        expect(
          BarcodeParser.resolveRenderSymbology('893000000001'),
          LabelBarcodeSymbology.code128,
        );
        expect(
          BarcodeParser.resolveRenderSymbology('LOC-A010101'),
          LabelBarcodeSymbology.code128,
        );
        expect(
          BarcodeParser.resolveRenderSymbology('Sản phẩm tiếng Việt'),
          LabelBarcodeSymbology.unsupported,
        );
      });
    });
  });
}
