import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wms/core/widgets/async_panel.dart';
import 'package:smart_wms/core/widgets/workspace_layout.dart';
import 'package:smart_wms/features/auth/presentation/controllers/auth_controller.dart';
import 'package:smart_wms/features/auth/presentation/states/auth_state.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/product_controller.dart';
import 'package:smart_wms/features/inventory/presentation/widgets/inventory_edit_dialog.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';
import 'package:smart_wms/features/labels/presentation/widgets/batch_label_print_dialog.dart';
import 'package:smart_wms/features/labels/presentation/widgets/label_preview_dialog.dart';

class ProductListScreen extends ConsumerStatefulWidget {
  const ProductListScreen({super.key});
  @override
  ConsumerState<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends ConsumerState<ProductListScreen> {
  String query = '';
  String? unit;
  bool selectionMode = false;
  final Set<String> selectedIds = <String>{};
  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final editor =
        auth is AuthAuthenticated && auth.profile.role.isManagerOrAbove;
    return Scaffold(
      body: AsyncPanel(
        value: ref.watch(productControllerProvider),
        onRetry: () => ref.invalidate(productControllerProvider),
        builder: (products) {
          final units = products.map((p) => p.unit).toSet().toList()..sort();
          final filtered = products
              .where(
                (p) =>
                    (unit == null || unit == p.unit) &&
                    '${p.name} ${p.sku} ${p.barcode}'.toLowerCase().contains(
                      query.toLowerCase(),
                    ),
              )
              .toList();
          return WorkspaceContent(
            child: Column(
              children: [
                Padding(
                  padding: workspacePadding(context).copyWith(bottom: 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WorkspaceHeader(
                        title: 'Sản phẩm',
                        description: 'Tra cứu SKU, mã vạch và đơn vị hàng hóa.',
                        actions: [
                          OutlinedButton.icon(
                            onPressed: () => setState(() {
                              selectionMode = !selectionMode;
                              if (!selectionMode) selectedIds.clear();
                            }),
                            icon: Icon(
                              selectionMode
                                  ? Icons.close
                                  : Icons.qr_code_2_outlined,
                            ),
                            label: Text(
                              selectionMode ? 'Hủy chọn' : 'In nhãn hàng loạt',
                            ),
                          ),
                          if (editor)
                            FilledButton.icon(
                              onPressed: () => showDialog<void>(
                                context: context,
                                builder: (_) => const InventoryEditDialog(),
                              ),
                              icon: const Icon(Icons.add),
                              label: const Text('Thêm'),
                            ),
                        ],
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: TextField(
                          decoration: const InputDecoration(
                            labelText: 'Tìm tên, SKU hoặc mã vạch',
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (v) => setState(() => query = v),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 52,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(
                      horizontal: workspacePadding(context).left,
                    ),
                    children: [
                      ChoiceChip(
                        label: const Text('Tất cả đơn vị'),
                        selected: unit == null,
                        onSelected: (_) => setState(() => unit = null),
                      ),
                      for (final value in units)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text(value),
                            selected: unit == value,
                            onSelected: (_) => setState(() => unit = value),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: workspacePadding(context)
                      .copyWith(top: 0, bottom: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${filtered.length} sản phẩm',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                if (selectionMode)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      workspacePadding(context).left,
                      0,
                      workspacePadding(context).right,
                      8,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton(
                          onPressed: filtered.isEmpty
                              ? null
                              : () => setState(
                                  () => selectedIds.addAll(
                                    filtered.map((p) => p.id),
                                  ),
                                ),
                          child: const Text('Chọn tất cả'),
                        ),
                        TextButton(
                          onPressed: selectedIds.isEmpty
                              ? null
                              : () => setState(selectedIds.clear),
                          child: const Text('Bỏ chọn'),
                        ),
                        FilledButton.icon(
                          onPressed: selectedIds.isEmpty
                              ? null
                              : () {
                                  final selectedProducts = products
                                      .where((p) => selectedIds.contains(p.id))
                                      .map(LabelItem.fromProduct)
                                      .toList();
                                  if (selectedProducts.isEmpty) return;
                                  BatchLabelPrintDialog.show(
                                    context,
                                    items: selectedProducts,
                                  );
                                },
                          icon: const Icon(Icons.print_outlined),
                          label: Text('In nhãn (${selectedIds.length})'),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'Không có sản phẩm phù hợp. Hãy đổi từ khóa hoặc bộ lọc.',
                          ),
                        )
                      : ListView.separated(
                          padding: EdgeInsets.symmetric(
                            horizontal: workspacePadding(context).left,
                          ),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final product = filtered[index];
                            final selected = selectedIds.contains(product.id);
                            return ListTile(
                              minVerticalPadding: 12,
                              leading: selectionMode
                                  ? Checkbox(
                                      value: selected,
                                      onChanged: (checked) => setState(() {
                                        if (checked ?? false) {
                                          selectedIds.add(product.id);
                                        } else {
                                          selectedIds.remove(product.id);
                                        }
                                      }),
                                    )
                                  : Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primaryContainer,
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: Icon(
                                        Icons.inventory_2_outlined,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimaryContainer,
                                      ),
                                    ),
                              title: Text(
                                product.name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              subtitle: Text(
                                'SKU ${product.sku} · ${product.unit}\nMã vạch ${product.barcode}',
                              ),
                              isThreeLine: true,
                              trailing: selectionMode
                                  ? null
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Xem mã QR & in nhãn',
                                          onPressed: () =>
                                              LabelPreviewDialog.show(
                                                context,
                                                item: LabelItem.fromProduct(
                                                  product,
                                                ),
                                              ),
                                          icon: const Icon(Icons.qr_code_2),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                              onTap: selectionMode
                                  ? () => setState(() {
                                      if (selected) {
                                        selectedIds.remove(product.id);
                                      } else {
                                        selectedIds.add(product.id);
                                      }
                                    })
                                  : () => context.go('/products/${product.id}'),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
