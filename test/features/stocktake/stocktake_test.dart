import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:smart_wms/core/di/auth_providers.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/core/utils/typedefs.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/stocktake/domain/stocktake_repository.dart';
import 'package:smart_wms/features/stocktake/domain/submit_count.dart';
import 'package:smart_wms/features/stocktake/presentation/stocktake_screen.dart';

class FakeCountRepository implements StocktakeRepository {
  int writes = 0;
  @override
  FutureVoid count(CountRequest request) async {
    writes++;
    return const Right(null);
  }

  @override
  FutureEither<List<LedgerEvent>> history(String id) async => const Right([]);
}

void main() {
  const valid = CountRequest(
    inventoryItemId: 'item',
    expectedOnHand: 10,
    countedQuantity: 8,
    reason: 'Count',
    idempotencyKey: 'key',
  );
  test('valid count reaches repository once', () async {
    final repo = FakeCountRepository();
    expect((await SubmitCount(repo)(valid, 2)).isRight(), isTrue);
    expect(repo.writes, 1);
  });
  test('count below reservations is blocked before network', () async {
    final repo = FakeCountRepository();
    expect((await SubmitCount(repo)(valid, 9)).isLeft(), isTrue);
    expect(repo.writes, 0);
  });
  test('blank reason is rejected', () async {
    final repo = FakeCountRepository();
    const empty = CountRequest(
      inventoryItemId: 'item',
      expectedOnHand: 10,
      countedQuantity: 8,
      reason: ' ',
      idempotencyKey: 'key',
    );
    expect((await SubmitCount(repo)(empty, 0)).isLeft(), isTrue);
  });
  testWidgets('shows loading then empty stock', (tester) async {
    final repo = PreviewRepository();
    addTearDown(repo.dispose);
    final completer = Completer<List<InventoryItem>>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          inventoryRepositoryProvider.overrideWithValue(repo),
          stockOverviewItemsProvider.overrideWith((ref) => completer.future),
        ],
        child: const MaterialApp(home: StocktakeScreen()),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    completer.complete([]);
    await tester.pumpAndSettle();
    expect(find.text('Chưa có tồn kho để kiểm kê.'), findsOneWidget);
  });
  testWidgets('hides raw failures and offers retry', (tester) async {
    final repo = PreviewRepository();
    addTearDown(repo.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repo),
          inventoryRepositoryProvider.overrideWithValue(repo),
          stockOverviewItemsProvider.overrideWith(
            (ref) async => throw StateError('private details'),
          ),
        ],
        child: const MaterialApp(home: StocktakeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Không tải được tồn kho. Thử lại'), findsOneWidget);
    expect(find.textContaining('private details'), findsNothing);
  });
}
