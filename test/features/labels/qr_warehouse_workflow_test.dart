import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:image/image.dart' as img;
import 'package:smart_wms/core/di/auth_providers.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/di/stocktake_providers.dart';
import 'package:smart_wms/core/enums/order_status.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/enums/user_role.dart';
import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/core/utils/internal_code_generator.dart';
import 'package:smart_wms/core/utils/typedefs.dart';
import 'package:smart_wms/features/inbound/domain/entities/warehouse_order.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';
import 'package:smart_wms/features/inventory/domain/usecases/maintain_inventory_usecase.dart';
import 'package:smart_wms/features/inventory/domain/usecases/read_inventory_usecase.dart';
import 'package:smart_wms/features/labels/presentation/services/label_png_exporter.dart';
import 'package:smart_wms/features/orders/domain/repositories/order_workflow_repository.dart';
import 'package:smart_wms/features/orders/domain/usecases/order_workspace_usecase.dart';
import 'package:smart_wms/features/stocktake/domain/stocktake_repository.dart';
import 'package:smart_wms/features/stocktake/presentation/stocktake_screen.dart';
import 'package:zxing2/qrcode.dart';

class _InMemoryWarehouseRepo extends PreviewRepository
    implements StocktakeRepository {
  final List<LedgerEvent> ledger = <LedgerEvent>[];

  @override
  FutureEither<OrderConfirmationOutcome> confirm({
    required String orderId,
    required OrderType type,
    required Map<String, int> actualQuantities,
    required String idempotencyKey,
  }) async {
    final idx = orders.indexWhere((o) => o.id == orderId);
    if (idx < 0) return const Left(PreviewRepository.missing);
    final order = orders[idx];

    for (final line in order.items) {
      final qty = actualQuantities[line.id] ?? 0;
      final locationId = line.locationId ?? '';
      final stockIdx = stock.indexWhere(
        (s) => s.productId == line.productId && s.locationId == locationId,
      );

      if (type == OrderType.inbound) {
        if (stockIdx >= 0) {
          final current = stock[stockIdx];
          final nextOnHand = current.quantityOnHand + qty;
          stock[stockIdx] = InventoryItem(
            id: current.id,
            productId: current.productId,
            productName: current.productName,
            locationId: current.locationId,
            locationLabel: current.locationLabel,
            quantityOnHand: nextOnHand,
            quantityReserved: current.quantityReserved,
            lotNumber: current.lotNumber,
          );
          ledger.insert(
            0,
            LedgerEvent(
              type: 'INBOUND',
              delta: qty,
              balance: nextOnHand,
              createdAt: DateTime.now(),
              note: order.orderCode,
            ),
          );
        } else {
          final prod = products.firstWhere((p) => p.id == line.productId);
          final loc = locations.firstWhere((l) => l.id == locationId);
          final item = InventoryItem(
            id: 'stk-${stock.length + 1}',
            productId: line.productId,
            productName: prod.name,
            locationId: locationId,
            locationLabel: loc.displayLabel,
            quantityOnHand: qty,
            quantityReserved: 0,
            lotNumber: 'LOT-QR-01',
          );
          stock.add(item);
          ledger.insert(
            0,
            LedgerEvent(
              type: 'INBOUND',
              delta: qty,
              balance: qty,
              createdAt: DateTime.now(),
              note: order.orderCode,
            ),
          );
        }
      } else {
        if (stockIdx < 0 || stock[stockIdx].quantityAvailable < qty) {
          return const Left(
            ServerFailure(
              message: 'Tồn kho khả dụng không đủ để xuất.',
              statusCode: 409,
            ),
          );
        }
        final current = stock[stockIdx];
        final nextOnHand = current.quantityOnHand - qty;
        stock[stockIdx] = InventoryItem(
          id: current.id,
          productId: current.productId,
          productName: current.productName,
          locationId: current.locationId,
          locationLabel: current.locationLabel,
          quantityOnHand: nextOnHand,
          quantityReserved: current.quantityReserved,
          lotNumber: current.lotNumber,
        );
        ledger.insert(
          0,
          LedgerEvent(
            type: 'OUTBOUND',
            delta: -qty,
            balance: nextOnHand,
            createdAt: DateTime.now(),
            note: order.orderCode,
          ),
        );
      }
    }

    final completed = WarehouseOrder(
      id: order.id,
      orderCode: order.orderCode,
      type: order.type,
      status: OrderStatus.completed,
      createdBy: order.createdBy,
      approvedBy: order.approvedBy,
      note: order.note,
      items: order.items,
      createdAt: order.createdAt,
      updatedAt: DateTime.now(),
    );
    orders[idx] = completed;
    return const Right(OrderConfirmationOutcome.applied);
  }

  @override
  FutureVoid count(CountRequest request) async {
    final idx = stock.indexWhere((s) => s.id == request.inventoryItemId);
    if (idx < 0) return const Left(PreviewRepository.missing);
    final current = stock[idx];
    final delta = request.countedQuantity - current.quantityOnHand;
    stock[idx] = InventoryItem(
      id: current.id,
      productId: current.productId,
      productName: current.productName,
      locationId: current.locationId,
      locationLabel: current.locationLabel,
      quantityOnHand: request.countedQuantity,
      quantityReserved: current.quantityReserved,
      lotNumber: current.lotNumber,
    );
    ledger.insert(
      0,
      LedgerEvent(
        type: 'ADJUSTMENT',
        delta: delta,
        balance: request.countedQuantity,
        createdAt: DateTime.now(),
        note: request.reason,
      ),
    );
    return const Right(null);
  }

  @override
  FutureEither<List<LedgerEvent>> history(String id) async =>
      Right(List.unmodifiable(ledger));
}

String _decodeQr(Uint8List pngBytes) {
  final decoded = img.decodePng(pngBytes)!;
  final pixels = Int32List(decoded.width * decoded.height);
  var i = 0;
  for (var y = 0; y < decoded.height; y++) {
    for (var x = 0; x < decoded.width; x++) {
      final p = decoded.getPixel(x, y);
      pixels[i++] = (p.r.toInt() << 16) | (p.g.toInt() << 8) | p.b.toInt();
    }
  }
  return QRCodeReader()
      .decode(
        BinaryBitmap(
          HybridBinarizer(
            RGBLuminanceSource(decoded.width, decoded.height, pixels),
          ),
        ),
      )
      .text;
}

void main() {
  const exporter = LabelPngExporter();

  group('QR warehouse closed-loop workflows & RBAC (TASK-QR-20..23)', () {
    testWidgets(
      'executes Create -> QR -> Scan -> Inbound (+100) -> Outbound (-30, oversell blocked) -> Stocktake (70 vs 68 -> -2)',
      (tester) async {
        final repo = _InMemoryWarehouseRepo();
        addTearDown(repo.dispose);

        await repo.signIn(email: 'manager@preview.local', password: 'test');
        final manager = (await repo.getCurrentProfile()).getOrElse(
          (l) => throw StateError(l.message),
        );

        final maintain = MaintainInventoryUseCase(repo);
        final read = ReadInventoryUseCase(repo);
        final ordersUseCase = OrderWorkspaceUseCase(repo);

        // 1. Create product & location with generated internal identifiers.
        final productBarcode = InternalCodeGenerator.generateProductBarcode(
          sku: 'QRTEST',
          randomInt: (_) => 5,
        );
        final locationBarcode = InternalCodeGenerator.generateLocationBarcode(
          zoneCode: 'Z',
          aisleCode: '09',
          rackCode: '01',
          binCode: '01',
        );

        final savedProduct = (await maintain.saveProduct(
          Product(
            id: '',
            sku: 'QRTEST',
            barcode: productBarcode,
            name: 'Sản phẩm kiểm thử QR',
            unit: 'cái',
            minSafetyStock: 10,
          ),
          manager.role,
        )).getOrElse((l) => throw StateError(l.message));

        final savedLocation = (await maintain.saveLocation(
          Location(
            id: '',
            zoneCode: 'Z',
            aisleCode: '09',
            rackCode: '01',
            binCode: '01',
            locationBarcode: locationBarcode,
            maxCapacityKg: 300,
          ),
          manager.role,
        )).getOrElse((l) => throw StateError(l.message));

        // 2. Generate QR PNGs and decode independently.
        final prodPng = await tester.runAsync(
          () => exporter.renderQrPng(savedProduct.barcode),
        );
        final locPng = await tester.runAsync(
          () => exporter.renderQrPng(savedLocation.locationBarcode),
        );
        final decodedProdCode = _decodeQr(prodPng!);
        final decodedLocCode = _decodeQr(locPng!);
        expect(decodedProdCode, savedProduct.barcode);
        expect(decodedLocCode, savedLocation.locationBarcode);

        // 3. Lookup via decoded QR — stock must NOT increase on scan.
        final prodLookup = await read.lookupAny(decodedProdCode);
        final locLookup = await read.lookupAny(decodedLocCode);
        expect(prodLookup, isA<BarcodeLookupProduct>());
        expect(locLookup, isA<BarcodeLookupLocation>());
        final scannedProduct = (prodLookup as BarcodeLookupProduct).product;
        final scannedLocation = (locLookup as BarcodeLookupLocation).location;
        expect(
          repo.stock.where((s) => s.productId == scannedProduct.id),
          isEmpty,
        );

        // 4. TASK-QR-20: Inbound 100 units -> approve -> confirm -> check +100 & ledger.
        final inboundDraft = (await ordersUseCase.save(
          type: OrderType.inbound,
          profile: manager,
          requestId: 'req-in-1',
          items: [
            WarehouseOrderItem(
              id: 'line-in-1',
              orderId: '',
              productId: scannedProduct.id,
              productName: scannedProduct.name,
              locationId: scannedLocation.id,
              expectedQuantity: 100,
              actualQuantity: 0,
            ),
          ],
        )).getOrElse((l) => throw StateError(l.message));

        final approvedInbound = (await ordersUseCase.review(
          inboundDraft,
          manager,
          approve: true,
          idempotencyKey: 'rev-in-1',
        )).getOrElse((l) => throw StateError(l.message));

        final confirmedInbound = (await ordersUseCase.confirm(
          approvedInbound,
          manager,
          actualQuantities: {approvedInbound.items.single.id: 100},
          idempotencyKey: 'conf-in-1',
        )).getOrElse((l) => throw StateError(l.message));

        expect(confirmedInbound, OrderConfirmationOutcome.applied);
        expect(
          repo.orders.firstWhere((o) => o.id == approvedInbound.id).status,
          OrderStatus.completed,
        );
        expect(
          repo.stock
              .singleWhere((s) => s.productId == scannedProduct.id)
              .quantityOnHand,
          100,
        );
        expect(repo.ledger.first.type, 'INBOUND');
        expect(repo.ledger.first.delta, 100);
        expect(repo.ledger.first.balance, 100);

        // 5. TASK-QR-21: Outbound 30 units -> remaining 70; oversell 75 blocked.
        final outboundDraft = (await ordersUseCase.save(
          type: OrderType.outbound,
          profile: manager,
          requestId: 'req-out-1',
          stock: repo.stock,
          items: [
            WarehouseOrderItem(
              id: 'line-out-1',
              orderId: '',
              productId: scannedProduct.id,
              productName: scannedProduct.name,
              locationId: scannedLocation.id,
              expectedQuantity: 30,
              actualQuantity: 0,
            ),
          ],
        )).getOrElse((l) => throw StateError(l.message));

        final approvedOutbound = (await ordersUseCase.review(
          outboundDraft,
          manager,
          approve: true,
          idempotencyKey: 'rev-out-1',
        )).getOrElse((l) => throw StateError(l.message));

        await ordersUseCase.confirm(
          approvedOutbound,
          manager,
          actualQuantities: {approvedOutbound.items.single.id: 30},
          idempotencyKey: 'conf-out-1',
        );

        expect(
          repo.stock
              .singleWhere((s) => s.productId == scannedProduct.id)
              .quantityOnHand,
          70,
        );
        expect(repo.ledger.first.type, 'OUTBOUND');
        expect(repo.ledger.first.delta, -30);
        expect(repo.ledger.first.balance, 70);

        // Oversell 75 (> 70) must be blocked.
        final oversellResult = await ordersUseCase.save(
          type: OrderType.outbound,
          profile: manager,
          requestId: 'req-out-oversell',
          stock: repo.stock,
          items: [
            WarehouseOrderItem(
              id: 'line-out-2',
              orderId: '',
              productId: scannedProduct.id,
              productName: scannedProduct.name,
              locationId: scannedLocation.id,
              expectedQuantity: 75,
              actualQuantity: 0,
            ),
          ],
        );
        expect(oversellResult.isLeft(), isTrue);
        expect(
          repo.stock
              .singleWhere((s) => s.productId == scannedProduct.id)
              .quantityOnHand,
          70,
        );

        // 6. TASK-QR-22: Stocktake screen scan location QR -> count 68 -> delta -2 -> save.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(repo),
              inventoryRepositoryProvider.overrideWithValue(repo),
              stocktakeRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(home: StocktakeScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Quét mã vị trí hoặc sản phẩm'),
          decodedLocCode,
        );
        await tester.tap(find.text('Tìm mã'));
        await tester.pumpAndSettle();

        expect(find.text('Tồn sổ: 70 · Giữ chỗ: 0'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Số lượng đếm thực tế'),
          '68',
        );
        await tester.pumpAndSettle();
        expect(find.text('Chênh lệch: -2'), findsOneWidget);

        // Stock must NOT change until Lưu kiểm kê is tapped.
        expect(
          repo.stock
              .singleWhere((s) => s.productId == scannedProduct.id)
              .quantityOnHand,
          70,
        );

        await tester.enterText(
          find.widgetWithText(TextField, 'Lý do kiểm kê'),
          'Kiểm kê định kỳ QR',
        );
        await tester.tap(find.text('Lưu kiểm kê'));
        await tester.pumpAndSettle();

        expect(find.text('Đã lưu kiểm kê.'), findsOneWidget);
        expect(
          repo.stock
              .singleWhere((s) => s.productId == scannedProduct.id)
              .quantityOnHand,
          68,
        );
        expect(repo.ledger.first.type, 'ADJUSTMENT');
        expect(repo.ledger.first.delta, -2);
        expect(repo.ledger.first.balance, 68);
      },
    );

    testWidgets(
      'enforces RBAC for STAFF, MANAGER, and ADMIN during QR workflows (TASK-QR-23)',
      (tester) async {
        final repo = _InMemoryWarehouseRepo();
        addTearDown(repo.dispose);
        final maintain = MaintainInventoryUseCase(repo);
        final ordersUseCase = OrderWorkspaceUseCase(repo);

        await repo.signIn(email: 'staff@preview.local', password: 'test');
        final staff = (await repo.getCurrentProfile()).getOrElse(
          (l) => throw StateError(l.message),
        );

        // STAFF cannot create/delete products/locations or approve orders.
        final staffSaveProd = await maintain.saveProduct(
          const Product(
            id: '',
            sku: 'STF-1',
            barcode: 'PRD-STF-1',
            name: 'Blocked',
            unit: 'cái',
            minSafetyStock: 0,
          ),
          staff.role,
        );
        expect(staffSaveProd.isLeft(), isTrue);

        final staffSaveLoc = await maintain.saveLocation(
          const Location(
            id: '',
            zoneCode: 'A',
            aisleCode: '1',
            rackCode: '1',
            binCode: '1',
            locationBarcode: 'LOC-STF-1',
          ),
          staff.role,
        );
        expect(staffSaveLoc.isLeft(), isTrue);

        final staffOrder = (await ordersUseCase.save(
          type: OrderType.inbound,
          profile: staff,
          requestId: 'req-stf-1',
          items: [
            const WarehouseOrderItem(
              id: 'l-1',
              orderId: '',
              productId: 'p-1',
              locationId: 'l-1',
              expectedQuantity: 5,
              actualQuantity: 0,
            ),
          ],
        )).getOrElse((l) => throw StateError(l.message));
        expect(
          (await ordersUseCase.review(
            staffOrder,
            staff,
            approve: true,
            idempotencyKey: 'rev-stf',
          )).isLeft(),
          isTrue,
        );

        // STAFF cannot submit stocktake counts in StocktakeScreen.
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(repo),
              inventoryRepositoryProvider.overrideWithValue(repo),
              stocktakeRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(home: StocktakeScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Quét mã vị trí hoặc sản phẩm'),
          'LOC-A010101',
        );
        await tester.tap(find.text('Tìm mã'));
        await tester.pumpAndSettle();
        expect(
          find.text('STAFF được xem lịch sử; kiểm kê cần MANAGER hoặc ADMIN.'),
          findsOneWidget,
        );
        expect(find.text('Lưu kiểm kê'), findsNothing);

        // MANAGER can create, cannot delete; ADMIN can delete unreferenced product.
        final unref = (await maintain.saveProduct(
          const Product(
            id: '',
            sku: 'TEMP-DEL',
            barcode: 'PRD-TEMP-DEL',
            name: 'Temp Delete',
            unit: 'cái',
            minSafetyStock: 0,
          ),
          UserRole.manager,
        )).getOrElse((l) => throw StateError(l.message));
        expect(
          (await maintain.deleteProduct(unref.id, UserRole.manager)).isLeft(),
          isTrue,
        );
        expect(
          (await maintain.deleteProduct(unref.id, UserRole.admin)).isRight(),
          isTrue,
        );
      },
    );
  });
}
