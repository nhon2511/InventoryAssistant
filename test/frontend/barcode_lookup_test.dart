import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wms/app/router/route_names.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/core/preview/preview_mode.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/core/utils/typedefs.dart';
import 'package:smart_wms/features/inbound/presentation/widgets/barcode_lookup_screen.dart';
import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';

class _Catalog extends PreviewRepository {
  final barcodeRequests = <String>[];
  final firstRequest = Completer<Either<Failure, Product>>();
  bool simulateCollision = false;

  @override
  FutureEither<Product> getProductByBarcode(String barcode) {
    barcodeRequests.add(barcode);
    if (barcodeRequests.length == 1) return firstRequest.future;
    if (barcode == 'UNKNOWN') {
      return Future.value(
        const Left(ServerFailure(message: 'internal 404', statusCode: 404)),
      );
    }
    if (simulateCollision && barcode == 'COLLIDE-01') {
      return Future.value(Right(products.first));
    }
    return super.getProductByBarcode(barcode);
  }

  @override
  FutureEither<Location> getLocationByBarcode(String barcode) {
    if (simulateCollision && barcode == 'COLLIDE-01') {
      return Future.value(Right(locations.first));
    }
    return super.getLocationByBarcode(barcode);
  }
}

void main() {
  testWidgets(
    'lookup distinguishes offline, missing and found, and keeps the back stack',
    (tester) async {
      final catalog = _Catalog();
      addTearDown(catalog.dispose);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const BarcodeLookupScreen()),
          GoRoute(
            path: '/products/:productId',
            name: RouteNames.productDetail,
            builder: (_, state) => Scaffold(
              body: Text('Product detail ${state.pathParameters['productId']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inventoryRepositoryProvider.overrideWithValue(catalog),
            frontendPreviewProvider.overrideWithValue(false),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      final input = find.byType(TextField);
      final lookup = find.text('Tra mã thủ công');

      await tester.tap(lookup);
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng nhập mã vạch.'), findsOneWidget);
      expect(catalog.barcodeRequests, isEmpty);

      await tester.enterText(input, ' 893000000001 ');
      await tester.tap(lookup);
      await tester.pump();
      expect(tester.widget<TextField>(input).readOnly, isTrue);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      catalog.firstRequest.complete(const Left(NetworkFailure()));
      await tester.pumpAndSettle();
      expect(
        find.text('Không tra được mã. Kiểm tra kết nối rồi thử lại.'),
        findsOneWidget,
      );
      expect(catalog.barcodeRequests, ['893000000001']);
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Găng tay bảo hộ'), findsOneWidget);

      await tester.tap(find.text('Găng tay bảo hộ'));
      await tester.pumpAndSettle();
      expect(find.text('Product detail p-1'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Găng tay bảo hộ'), findsOneWidget);

      await tester.enterText(input, 'UNKNOWN');
      await tester.pumpAndSettle();
      expect(find.text('Găng tay bảo hộ'), findsNothing);
      await tester.tap(lookup);
      await tester.pumpAndSettle();
      expect(
        find.text('Không tìm thấy sản phẩm hoặc vị trí theo mã này.'),
        findsOneWidget,
      );
      expect(find.text('internal 404'), findsNothing);

      // Location lookup works from the unified lookup screen.
      await tester.enterText(input, 'LOC-A010101');
      await tester.pumpAndSettle();
      await tester.tap(lookup);
      await tester.pumpAndSettle();
      expect(find.text('A-01-01-01'), findsOneWidget);
      expect(find.textContaining('LOC-A010101'), findsWidgets);

      // Ambiguous collision between product and location is explicitly flagged.
      catalog.simulateCollision = true;
      await tester.enterText(input, 'COLLIDE-01');
      await tester.pumpAndSettle();
      await tester.tap(lookup);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Cảnh báo trùng mã định danh'),
        findsOneWidget,
      );
    },
  );
}
