import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/core/utils/typedefs.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';
import 'package:smart_wms/features/inventory/domain/repositories/inventory_repository.dart';

/// Result of looking up an identifier across both products and locations.
sealed class BarcodeLookupOutcome {
  const BarcodeLookupOutcome();
}

class BarcodeLookupProduct extends BarcodeLookupOutcome {
  const BarcodeLookupProduct(this.product);

  final Product product;
}

class BarcodeLookupLocation extends BarcodeLookupOutcome {
  const BarcodeLookupLocation(this.location);

  final Location location;
}

class BarcodeLookupAmbiguous extends BarcodeLookupOutcome {
  const BarcodeLookupAmbiguous({required this.product, required this.location});

  final Product product;
  final Location location;
}

class BarcodeLookupNotFound extends BarcodeLookupOutcome {
  const BarcodeLookupNotFound();
}

class BarcodeLookupError extends BarcodeLookupOutcome {
  const BarcodeLookupError(this.failure);

  final Failure failure;
}

class ReadInventoryUseCase {
  const ReadInventoryUseCase(this.repository);
  final InventoryRepository repository;
  FutureEither<List<InventoryItem>> stock() =>
      repository.getAllInventoryItems();
  FutureEither<Product> product(String id) => repository.getProductById(id);
  FutureEither<Product> barcode(String code) =>
      repository.getProductByBarcode(code.trim());
  FutureEither<Location> locationBarcode(String code) =>
      repository.getLocationByBarcode(code.trim());
  FutureEither<List<InventoryItem>> productStock(String id) =>
      repository.getStockByProduct(id);

  /// Looks up [code] across both products and locations, surfacing ambiguity
  /// when the same identifier exists on both entity types.
  Future<BarcodeLookupOutcome> lookupAny(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      return const BarcodeLookupError(
        ServerFailure(message: 'Vui lòng nhập mã định danh.', statusCode: 400),
      );
    }
    final productResult = await repository.getProductByBarcode(trimmed);
    final productFailure = productResult.fold((f) => f, (_) => null);
    if (productFailure != null && productFailure.statusCode != 404) {
      return BarcodeLookupError(productFailure);
    }

    final locationResult = await repository.getLocationByBarcode(trimmed);
    final locationFailure = locationResult.fold((f) => f, (_) => null);
    if (locationFailure != null && locationFailure.statusCode != 404) {
      return BarcodeLookupError(locationFailure);
    }

    final matchedProduct = productResult.fold((_) => null, (p) => p);
    final matchedLocation = locationResult.fold((_) => null, (l) => l);

    if (matchedProduct != null && matchedLocation != null) {
      return BarcodeLookupAmbiguous(
        product: matchedProduct,
        location: matchedLocation,
      );
    }
    if (matchedProduct != null) {
      return BarcodeLookupProduct(matchedProduct);
    }
    if (matchedLocation != null) {
      return BarcodeLookupLocation(matchedLocation);
    }
    return const BarcodeLookupNotFound();
  }
}
