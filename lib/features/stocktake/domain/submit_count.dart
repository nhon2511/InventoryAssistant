import 'package:fpdart/fpdart.dart';
import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/core/utils/typedefs.dart';

import 'package:smart_wms/features/stocktake/domain/stocktake_repository.dart';

class SubmitCount {
  const SubmitCount(this.repository);
  final StocktakeRepository repository;
  FutureVoid call(CountRequest request, int reserved) {
    if (request.countedQuantity < reserved ||
        request.countedQuantity < 0 ||
        request.countedQuantity > 2147483647 ||
        request.reason.trim().isEmpty) {
      return Future.value(
        const Left(
          ServerFailure(
            message:
                'Số đếm phải từ lượng giữ chỗ trở lên và cần lý do kiểm kê.',
          ),
        ),
      );
    }
    return repository.count(request);
  }
}
