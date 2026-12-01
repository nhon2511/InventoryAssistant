import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/errors/failure_state_error.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/stocktake/data/nest_stocktake_repository.dart';
import 'package:smart_wms/features/stocktake/domain/stocktake_repository.dart';
import 'package:smart_wms/features/stocktake/domain/submit_count.dart';

final stocktakeRepositoryProvider = Provider<StocktakeRepository>(
  (ref) => NestStocktakeRepository(
    NestStocktakeDataSource(ref.watch(nestApiClientProvider)),
  ),
);
final submitCountProvider = Provider(
  (ref) => SubmitCount(ref.watch(stocktakeRepositoryProvider)),
);
final stocktakeItemsProvider = FutureProvider.autoDispose<List<InventoryItem>>((
  ref,
) async {
  final repository = ref.watch(inventoryRepositoryProvider);
  final items = await ref.watch(stockOverviewItemsProvider.future);
  if (items.isEmpty) return items;
  final products = (await repository.getAllProducts()).fold(
    (f) => throw FailureStateError(f),
    (rows) => {for (final row in rows) row.id: row.name},
  );
  final locations = (await repository.getAllLocations()).fold(
    (f) => throw FailureStateError(f),
    (rows) => {for (final row in rows) row.id: row.locationBarcode},
  );
  return items
      .map(
        (item) => InventoryItem(
          id: item.id,
          productId: item.productId,
          locationId: item.locationId,
          quantityOnHand: item.quantityOnHand,
          quantityReserved: item.quantityReserved,
          lotNumber: item.lotNumber,
          expiryDate: item.expiryDate,
          updatedAt: item.updatedAt,
          productName: products[item.productId],
          locationLabel: locations[item.locationId],
        ),
      )
      .toList();
});
final ledgerHistoryProvider = FutureProvider.autoDispose
    .family<List<LedgerEvent>, String>((ref, id) async {
      final result = await ref.watch(stocktakeRepositoryProvider).history(id);
      return result.fold(
        (f) => throw FailureStateError(f),
        (events) => events,
      );
    });
