import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_wms/core/di/ai_assistant_providers.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/di/inventory_workspace_providers.dart';
import 'package:smart_wms/core/di/order_workspace_providers.dart';
import 'package:smart_wms/core/di/stocktake_providers.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:smart_wms/features/ai_assistant/data/datasources/nest_ai_remote_datasource.dart';
import 'package:smart_wms/features/inventory/data/datasources/inventory_remote_datasource.dart';
import 'package:smart_wms/features/inventory/data/repositories/nest_inventory_maintenance_repository.dart';
import 'package:smart_wms/features/orders/data/repositories/nest_order_workflow_repository.dart';
import 'package:smart_wms/features/stocktake/data/nest_stocktake_repository.dart';

class _DirectInventory extends Mock implements InventoryRemoteDataSource {}

void main() {
  test(
    'shared Web/Mobile composition routes protected workflows through Nest',
    () {
      final container = ProviderContainer(
        overrides: [
          nestApiClientProvider.overrideWithValue(
            NestApiClient(
              MockClient((_) async => http.Response('{}', 500)),
              () => 'synthetic-session',
              baseUrl: 'https://api.example.test',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(
        container.read(aiRemoteDataSourceProvider),
        isA<NestAiRemoteDataSource>(),
      );
      expect(
        container.read(orderWorkflowRepositoryProvider),
        isA<NestOrderWorkflowRepository>(),
      );
      expect(
        container.read(inventoryMaintenanceRepositoryProvider),
        isA<NestInventoryMaintenanceRepository>(),
      );
      expect(
        container.read(stocktakeRepositoryProvider),
        isA<NestStocktakeRepository>(),
      );
    },
  );

  for (final status in [200, 401, 403, 503]) {
    test(
      'catalog/stock use Nest and never Direct API fallback on $status',
      () async {
        final direct = _DirectInventory();
        final paths = <String>[];
        final container = ProviderContainer(
          overrides: [
            inventoryRemoteDataSourceProvider.overrideWithValue(direct),
            nestApiClientProvider.overrideWithValue(
              NestApiClient(
                MockClient((request) async {
                  expect(
                    request.headers['Authorization'],
                    'Bearer synthetic-session',
                  );
                  paths.add(request.url.path);
                  return http.Response(
                    jsonEncode({'success': status == 200, 'data': <dynamic>[]}),
                    status,
                  );
                }),
                () => 'synthetic-session',
                baseUrl: 'https://api.example.test',
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        final repository = container.read(inventoryRepositoryProvider);
        final products = await repository.getAllProducts();
        final locations = await repository.getAllLocations();
        final stock = await repository.getAllInventoryItems();
        expect(paths, [
          '/api/v1/products',
          '/api/v1/locations',
          '/api/v1/inventory/stock',
        ]);
        expect(products.isRight(), status == 200);
        expect(locations.isRight(), status == 200);
        expect(stock.isRight(), status == 200);
        if (status != 200) {
          expect(products.getLeft().toNullable()!.statusCode, status);
        }
        verifyZeroInteractions(direct);
      },
    );
  }
}
