import 'package:fpdart/fpdart.dart';
import 'package:smart_wms/core/enums/order_status.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/core/utils/typedefs.dart';
import 'package:smart_wms/features/inbound/domain/entities/warehouse_order.dart';
import 'package:smart_wms/features/orders/domain/repositories/order_workflow_repository.dart';

class PendingOrderWorkflowRepository implements OrderWorkflowRepository {
  const PendingOrderWorkflowRepository();
  static const failure = ServerFailure(
    message: 'Chưa khả dụng: chờ Nest xử lý workflow phiếu có idempotency và reservation.',
  );
  @override
  bool get available => false;
  @override
  FutureEither<List<WarehouseOrder>> list(OrderType type) async =>
      const Left(failure);
  @override
  FutureEither<WarehouseOrder> detail(String id) async => const Left(failure);
  @override
  FutureEither<WarehouseOrder> saveDraft({
    required OrderType type,
    required String createdBy,
    required List<WarehouseOrderItem> items,
    required String requestId,
    String? note,
  }) async => const Left(failure);
  @override
  FutureEither<WarehouseOrder> review({
    required String orderId,
    required OrderStatus expectedStatus,
    required bool approve,
    required String reviewerId,
    required String idempotencyKey,
  }) async => const Left(failure);
  @override
  FutureEither<WarehouseOrder> cancelConfirmed({required String orderId, required String idempotencyKey}) async => const Left(failure);
  @override
  FutureEither<OrderConfirmationOutcome> confirm({
    required String orderId,
    required OrderType type,
    required Map<String, int> actualQuantities,
    required String idempotencyKey,
  }) async => const Left(failure);
}
