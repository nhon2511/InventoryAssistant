import 'package:smart_wms/core/errors/failures.dart';

/// Preserves typed failure metadata in AsyncValue without Riverpod retrying Error.
class FailureStateError extends Error {
  FailureStateError(this.failure);
  final Failure failure;

  @override
  String toString() => 'FailureStateError(statusCode: ${failure.statusCode})';
}
