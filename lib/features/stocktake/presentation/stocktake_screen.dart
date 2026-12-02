import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/di/stocktake_providers.dart';
import 'package:smart_wms/core/enums/user_role.dart';
import 'package:smart_wms/features/auth/presentation/controllers/auth_controller.dart';
import 'package:smart_wms/features/auth/presentation/states/auth_state.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/inventory_workspace_controller.dart';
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
  InventoryItem? selected;
  bool saving = false;
  String key = const Uuid().v4();
  String? message;
  @override
  void dispose() {
    quantity.dispose();
    reason.dispose();
    super.dispose();
  }

  void changed(String _) {
    key = const Uuid().v4();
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
            data: (rows) => rows.isEmpty
                ? const Center(child: Text('Chưa có tồn kho để kiểm kê.'))
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: selected?.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Dòng tồn kho',
                        ),
                        items: rows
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
                                  selected = rows.firstWhere((r) => r.id == id);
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
                  ),
          ),
        ),
      ),
    );
  }
}
