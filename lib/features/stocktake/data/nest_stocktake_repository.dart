import 'package:fpdart/fpdart.dart';
import 'package:smart_wms/core/errors/exceptions.dart';
import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:smart_wms/core/utils/typedefs.dart';

import 'package:smart_wms/features/stocktake/domain/stocktake_repository.dart';

class NestStocktakeDataSource {
  const NestStocktakeDataSource(this.api);
  final NestApiClient api;
  Future<void> count(CountRequest r) async {
    await api.post('/api/v1/warehouse/counts', {
      'inventoryItemId': r.inventoryItemId,
      'expectedOnHand': r.expectedOnHand,
      'countedQuantity': r.countedQuantity,
      'reason': r.reason,
      'idempotencyKey': r.idempotencyKey,
    });
  }

  Future<List<LedgerEvent>> history(String id) async {
    final result = await api.get(
      '/api/v1/warehouse/ledger?inventoryItemId=${Uri.encodeQueryComponent(id)}',
    );
    if (result is! List) throw const FormatException();
    return result.map((value) {
      if (value is! Map<String, dynamic>) throw const FormatException();
      final row = value;
      if (row['transactionType'] is! String ||
          row['delta'] is! int ||
          row['balance'] is! int ||
          row['createdAt'] is! String ||
          (row['note'] != null && row['note'] is! String)) {
        throw const FormatException();
      }
      return LedgerEvent(
        type: row['transactionType'] as String,
        delta: row['delta'] as int,
        balance: row['balance'] as int,
        createdAt: DateTime.parse(row['createdAt'] as String),
        note: row['note'] as String?,
      );
    }).toList();
  }
}

class NestStocktakeRepository implements StocktakeRepository {
  const NestStocktakeRepository(this.source);
  final NestStocktakeDataSource source;
  @override
  FutureVoid count(CountRequest request) async {
    try {
      await source.count(request);
      return const Right(null);
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message));
    }
  }

  @override
  FutureEither<List<LedgerEvent>> history(String id) async {
    try {
      return Right(await source.history(id));
    } on ServerException catch (e) {
      return Left(ServerFailure(message: e.message));
    } on FormatException {
      return const Left(
        ServerFailure(message: 'Lịch sử tồn kho không hợp lệ.'),
      );
    }
  }
}
