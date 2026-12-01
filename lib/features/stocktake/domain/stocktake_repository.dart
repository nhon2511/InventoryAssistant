import 'package:smart_wms/core/utils/typedefs.dart';

class CountRequest {
  const CountRequest({
    required this.inventoryItemId,
    required this.expectedOnHand,
    required this.countedQuantity,
    required this.reason,
    required this.idempotencyKey,
  });
  final String inventoryItemId;
  final int expectedOnHand;
  final int countedQuantity;
  final String reason;
  final String idempotencyKey;
}

class LedgerEvent {
  const LedgerEvent({
    required this.type,
    required this.delta,
    required this.balance,
    required this.createdAt,
    this.note,
  });
  final String type;
  final int delta;
  final int balance;
  final DateTime createdAt;
  final String? note;
}

abstract class StocktakeRepository {
  FutureVoid count(CountRequest request);
  FutureEither<List<LedgerEvent>> history(String inventoryItemId);
}
