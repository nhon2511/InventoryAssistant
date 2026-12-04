import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/features/inbound/domain/usecases/batch_barcode_debounce.dart';

void main() {
  test('holding the same code in view does not increment the count', () {
    final debounce = BatchBarcodeDebounce();
    expect(debounce.accept('A', Duration.zero), isTrue);
    for (var ms = 500; ms <= 5000; ms += 500) {
      expect(debounce.accept('A', Duration(milliseconds: ms)), isFalse);
    }
  });

  test('alternating frames keep independent quiet intervals for each code', () {
    final debounce = BatchBarcodeDebounce();
    bool scan(String code, int ms) =>
        debounce.accept(code, Duration(milliseconds: ms));

    expect(scan('A', 0), isTrue);
    expect(scan('B', 400), isTrue);
    expect(scan('A', 800), isFalse);
    expect(scan('B', 1100), isFalse);
    expect(scan('A', 2000), isTrue);
    debounce.reset();
    expect(scan('A', 2001), isTrue);
  });
}
