import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/di/stocktake_providers.dart';
import 'package:smart_wms/core/enums/user_role.dart';
import 'package:smart_wms/features/auth/presentation/controllers/auth_controller.dart';
import 'package:smart_wms/features/auth/presentation/states/auth_state.dart';
import 'package:smart_wms/features/inbound/presentation/widgets/camera_scan_dialog.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/inventory_workspace_controller.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/location_controller.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/product_controller.dart';
import 'package:smart_wms/features/stocktake/domain/stocktake_repository.dart';
import 'package:uuid/uuid.dart';

class StocktakeScreen extends ConsumerStatefulWidget {
  const StocktakeScreen({super.key});
  @override
  ConsumerState<StocktakeScreen> createState() => _StocktakeScreenState();
}

class _StocktakeScreenState extends ConsumerState<StocktakeScreen> {
  final quantity = TextEditingController();
  final reason = TextEditingController();
  final scanInput = TextEditingController();
  InventoryItem? selected;
  String? activeLocationId;
  String? activeLocationLabel;
  bool saving = false;
  String key = const Uuid().v4();
  String? message;

  @override
  void dispose() {
    quantity.dispose();
    reason.dispose();
    scanInput.dispose();
    super.dispose();
  }

  void changed(String _) {
    setState(() => key = const Uuid().v4());
  }

  void applyScannedCode(
    String raw,
    List<InventoryItem> rows,
    List<Product> products,
    List<Location> locations,
  ) {
    final code = raw.trim();
    if (code.isEmpty) {
      setState(() => message = 'Vui lòng nhập hoặc quét mã định danh.');
      return;
    }

    final matchedLocation = locations
        .where((l) => l.locationBarcode == code)
        .firstOrNull;
    final matchedProduct = products.where((p) => p.barcode == code).firstOrNull;

    if (matchedLocation != null && matchedProduct != null) {
      setState(
        () => message = 'Cảnh báo trùng mã định danh giữa sản phẩm và vị trí kho. Không thể chọn tự động.',
      );
      return;
    }

    if (matchedLocation != null) {
      final filtered = rows
          .where((r) => r.locationId == matchedLocation.id)
          .toList();
      setState(() {
        activeLocationId = matchedLocation.id;
        activeLocationLabel =
            '${matchedLocation.displayLabel} (${matchedLocation.locationBarcode})';
        if (filtered.length == 1) {
          selected = filtered.first;
          quantity.text = selected!.quantityOnHand.toString();
          key = const Uuid().v4();
        } else if (selected?.locationId != matchedLocation.id) {
          selected = null;
          quantity.clear();
        }
        message =
            'Đã lọc ${filtered.length} dòng tồn tại vị trí ${matchedLocation.displayLabel}.';
      });
      return;
    }

    if (matchedProduct != null) {
      final scopeRows = activeLocationId == null
          ? rows
          : rows.where((r) => r.locationId == activeLocationId).toList();
      final matches = scopeRows
          .where((r) => r.productId == matchedProduct.id)
          .toList();
      if (matches.isEmpty) {
        setState(
          () => message =
              'Sản phẩm ${matchedProduct.name} chưa có dòng tồn kho phù hợp để kiểm kê.',
        );
        return;
      }
      setState(() {
        selected = matches.first;
        quantity.text = selected!.quantityOnHand.toString();
        key = const Uuid().v4();
        message = matches.length == 1
            ? 'Đã chọn ${matchedProduct.name} theo mã ${matchedProduct.barcode}.'
            : 'Tìm thấy ${matches.length} lô cho ${matchedProduct.name}; đang chọn dòng đầu tiên.';
      });
      return;
    }

    setState(
      () => message = 'Không tìm thấy vị trí hoặc sản phẩm theo mã $code.',
    );
  }

  Future<void> save() async {
    final item = selected;
    final count = int.tryParse(quantity.text.trim());
    if (item == null || count == null) {
      setState(() => message = 'Chọn dòng tồn kho và nhập số nguyên.');
      return;
    }
    setState(() {
      saving = true;
      message = null;
    });
    final result = await ref.read(submitCountProvider)(
      CountRequest(
        inventoryItemId: item.id,
        expectedOnHand: item.quantityOnHand,
        countedQuantity: count,
        reason: reason.text.trim(),
        idempotencyKey: key,
      ),
      item.quantityReserved,
    );
    if (!mounted) return;
    result.fold((f) => setState(() => message = f.message), (_) {
      setState(() {
        message = 'Đã lưu kiểm kê.';
        selected = null;
      });
      ref
        ..invalidate(stockOverviewItemsProvider)
        ..invalidate(stockSnapshotProvider)
        ..invalidate(productStockProvider)
        ..invalidate(ledgerHistoryProvider(item.id));
      key = const Uuid().v4();
    });
    setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final canCount =
        auth is AuthAuthenticated && auth.profile.role != UserRole.staff;
    final items = ref.watch(stocktakeItemsProvider);
    final products =
        ref.watch(productControllerProvider).asData?.value ?? const <Product>[];
    final locations =
        ref.watch(locationControllerProvider).asData?.value ??
        const <Location>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Kiểm kê & lịch sử tồn kho')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: items.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(stocktakeItemsProvider),
                child: const Text('Không tải được tồn kho. Thử lại'),
              ),
            ),
            data: (rows) {
              final visibleRows = activeLocationId == null
                  ? rows
                  : rows
                        .where((r) => r.locationId == activeLocationId)
                        .toList();
              final parsedCount = int.tryParse(quantity.text.trim());
              final selectedDelta = selected != null && parsedCount != null
                  ? parsedCount - selected!.quantityOnHand
                  : null;

              return rows.isEmpty
                  ? const Center(child: Text('Chưa có tồn kho để kiểm kê.'))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: scanInput,
                                enabled: !saving,
                                decoration: const InputDecoration(
                                  labelText: 'Quét mã vị trí hoặc sản phẩm',
                                  prefixIcon: Icon(Icons.qr_code_scanner),
                                ),
                                onSubmitted: (v) => applyScannedCode(
                                  v,
                                  rows,
                                  products,
                                  locations,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: FilledButton.tonal(
                                onPressed: saving
                                    ? null
                                    : () => applyScannedCode(
                                        scanInput.text,
                                        rows,
                                        products,
                                        locations,
                                      ),
                                child: const Text('Tìm mã'),
                              ),
                            ),
                            if (CameraScanDialog.supported) ...[
                              const SizedBox(width: 4),
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: IconButton.outlined(
                                  tooltip: 'Quét camera',
                                  onPressed: saving
                                      ? null
                                      : () async {
                                          final code = await showDialog<String>(
                                            context: context,
                                            builder: (_) =>
                                                const CameraScanDialog(),
                                          );
                                          if (code != null && mounted) {
                                            scanInput.text = code;
                                            applyScannedCode(
                                              code,
                                              rows,
                                              products,
                                              locations,
                                            );
                                          }
                                        },
                                  icon: const Icon(Icons.camera_alt_outlined),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (activeLocationLabel != null) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: InputChip(
                              label: Text('Vị trí: $activeLocationLabel'),
                              onDeleted: saving
                                  ? null
                                  : () => setState(() {
                                      activeLocationId = null;
                                      activeLocationLabel = null;
                                    }),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue:
                              visibleRows.any((r) => r.id == selected?.id)
                              ? selected?.id
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Dòng tồn kho',
                          ),
                          items: visibleRows
                              .map(
                                (r) => DropdownMenuItem(
                                  value: r.id,
                                  child: Text(
                                    '${r.productName ?? "Sản phẩm"} · ${r.locationLabel ?? "Vị trí"} · ${r.lotNumber ?? "Không lô"}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: saving
                              ? null
                              : (id) {
                                  setState(() {
                                    selected = visibleRows.firstWhere(
                                      (r) => r.id == id,
                                    );
                                    quantity.text = selected!.quantityOnHand
                                        .toString();
                                    key = const Uuid().v4();
                                    message = null;
                                  });
                                },
                        ),
                        if (selected case final item?) ...[
                          const SizedBox(height: 16),
                          Text(
                            'Tồn sổ: ${item.quantityOnHand} · Giữ chỗ: ${item.quantityReserved}',
                          ),
                          if (canCount) ...[
                            TextField(
                              controller: quantity,
                              enabled: !saving,
                              onChanged: changed,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Số lượng đếm thực tế',
                              ),
                            ),
                            if (selectedDelta != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  'Chênh lệch: ${selectedDelta > 0 ? "+$selectedDelta" : "$selectedDelta"}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: selectedDelta == 0
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                            TextField(
                              controller: reason,
                              enabled: !saving,
                              onChanged: changed,
                              maxLength: 1000,
                              decoration: const InputDecoration(
                                labelText: 'Lý do kiểm kê',
                              ),
                            ),
                            FilledButton(
                              onPressed: saving ? null : save,
                              child: Text(saving ? 'Đang lưu…' : 'Lưu kiểm kê'),
                            ),
                          ] else
                            const Text(
                              'STAFF được xem lịch sử; kiểm kê cần MANAGER hoặc ADMIN.',
                            ),
                          const SizedBox(height: 20),
                          const Text('50 biến động gần nhất'),
                          ref
                              .watch(ledgerHistoryProvider(item.id))
                              .when(
                                loading: () => const LinearProgressIndicator(),
                                error: (_, _) => TextButton(
                                  onPressed: () => ref.invalidate(
                                    ledgerHistoryProvider(item.id),
                                  ),
                                  child: const Text(
                                    'Không tải được lịch sử. Thử lại',
                                  ),
                                ),
                                data: (events) => events.isEmpty
                                    ? const Text('Chưa có biến động.')
                                    : Column(
                                        children: events
                                            .map(
                                              (e) => ListTile(
                                                title: Text(
                                                  '${e.type}: ${e.delta > 0 ? "+" : ""}${e.delta} · Tồn ${e.balance}',
                                                ),
                                                subtitle: Text(
                                                  '${DateFormat("dd/MM/yyyy HH:mm").format(e.createdAt.toLocal())}\n${e.note ?? ""}',
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                              ),
                        ],
                        if (message != null)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(message!),
                          ),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}
