import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/di/auth_providers.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/di/inventory_workspace_providers.dart';
import 'package:smart_wms/core/preview/preview_mode.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/core/widgets/barcode_view.dart';
import 'package:smart_wms/core/widgets/qr_code_view.dart';
import 'package:smart_wms/features/inventory/presentation/widgets/inventory_edit_dialog.dart';
import 'package:smart_wms/features/inventory/presentation/widgets/location_list_screen.dart';
import 'package:smart_wms/features/inventory/presentation/widgets/product_detail_screen.dart';
import 'package:smart_wms/features/inventory/presentation/widgets/product_list_screen.dart';
import 'package:smart_wms/features/labels/presentation/widgets/batch_label_print_dialog.dart';
import 'package:smart_wms/features/labels/presentation/widgets/label_preview_dialog.dart';

void main() {
  Widget wrap(PreviewRepository repo, Widget child) => ProviderScope(
    overrides: [
      frontendPreviewProvider.overrideWithValue(true),
      authRepositoryProvider.overrideWithValue(repo),
      inventoryRepositoryProvider.overrideWithValue(repo),
      inventoryMaintenanceRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(home: child),
  );

  group('Product & Location QR integration', () {
    testWidgets(
      'ProductDetailScreen displays QR and Barcode and opens LabelPreviewDialog for STAFF',
      (tester) async {
        final repo = PreviewRepository();
        addTearDown(repo.dispose);
        await repo.signIn(email: 'staff@preview.local', password: 'test');

        await tester.pumpWidget(
          wrap(repo, const ProductDetailScreen(productId: 'p-1')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Mã QR & Nhãn sản phẩm'), findsOneWidget);
        expect(find.byType(QrCodeView), findsOneWidget);
        expect(find.byType(BarcodeView), findsOneWidget);
        // STAFF cannot edit or delete, but can view and print labels.
        expect(find.text('Sửa'), findsNothing);
        expect(find.text('Xóa'), findsNothing);

        await tester.ensureVisible(find.text('In nhãn'));
        await tester.tap(find.text('In nhãn'));
        await tester.pumpAndSettle();
        expect(find.byType(LabelPreviewDialog), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ProductListScreen supports batch label selection and opens BatchLabelPrintDialog',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final repo = PreviewRepository();
        addTearDown(repo.dispose);
        await repo.signIn(email: 'staff@preview.local', password: 'test');

        await tester.pumpWidget(wrap(repo, const ProductListScreen()));
        await tester.pumpAndSettle();

        await tester.tap(find.text('In nhãn hàng loạt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chọn tất cả'));
        await tester.pumpAndSettle();
        expect(find.text('In nhãn (3)'), findsOneWidget);

        await tester.tap(find.text('In nhãn (3)'));
        await tester.pumpAndSettle();
        expect(find.byType(BatchLabelPrintDialog), findsOneWidget);
        expect(find.text('Tổng 3 nhãn · 1 trang'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'LocationListScreen opens QR label dialog and batch selection',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final repo = PreviewRepository();
        addTearDown(repo.dispose);
        await repo.signIn(email: 'manager@preview.local', password: 'test');

        await tester.pumpWidget(wrap(repo, const LocationListScreen()));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.qr_code_2).first);
        await tester.pumpAndSettle();
        expect(find.byType(LabelPreviewDialog), findsOneWidget);
        expect(find.text('LOC-A010101'), findsWidgets);

        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        await tester.tap(find.text('In nhãn hàng loạt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chọn tất cả'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('In nhãn (2)'));
        await tester.pumpAndSettle();
        expect(find.byType(BatchLabelPrintDialog), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'InventoryEditDialog generates internal codes without overwriting existing codes',
      (tester) async {
        final repo = PreviewRepository();
        addTearDown(repo.dispose);
        await repo.signIn(email: 'manager@preview.local', password: 'test');

        await tester.pumpWidget(
          wrap(repo, const InventoryEditDialog(isLocation: true)),
        );
        await tester.pumpAndSettle();

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'Z1');
        await tester.enterText(fields.at(1), 'A2');
        await tester.enterText(fields.at(2), 'R3');
        await tester.enterText(fields.at(3), 'B4');
        await tester.tap(find.byIcon(Icons.auto_awesome));
        await tester.pumpAndSettle();

        final barcodeCtrl = tester
            .widget<TextFormField>(fields.at(4))
            .controller!;
        expect(barcodeCtrl.text, 'LOC-Z1-A2-R3-B4');

        // Existing non-empty code must NOT be overwritten on second tap.
        await tester.enterText(fields.at(4), 'MANUFACTURER-999');
        await tester.tap(find.byIcon(Icons.auto_awesome));
        await tester.pumpAndSettle();
        expect(barcodeCtrl.text, 'MANUFACTURER-999');
        expect(tester.takeException(), isNull);
      },
    );
  });
}
