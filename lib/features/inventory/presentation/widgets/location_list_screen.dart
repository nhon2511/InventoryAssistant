import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smart_wms/core/widgets/async_panel.dart';
import 'package:smart_wms/core/widgets/confirm_dialog.dart';
import 'package:smart_wms/core/widgets/workspace_layout.dart';
import 'package:smart_wms/features/auth/presentation/controllers/auth_controller.dart';
import 'package:smart_wms/features/auth/presentation/states/auth_state.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/inventory_workspace_controller.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/location_controller.dart';
import 'package:smart_wms/features/inventory/presentation/widgets/inventory_edit_dialog.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';
import 'package:smart_wms/features/labels/presentation/widgets/batch_label_print_dialog.dart';
import 'package:smart_wms/features/labels/presentation/widgets/label_preview_dialog.dart';

class LocationListScreen extends ConsumerStatefulWidget {
  const LocationListScreen({super.key});
  @override
  ConsumerState<LocationListScreen> createState() => _LocationListScreenState();
}

class _LocationListScreenState extends ConsumerState<LocationListScreen> {
  String query = '';
  bool busy = false;
  bool selectionMode = false;
  final Set<String> selectedIds = <String>{};
  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final admin = auth is AuthAuthenticated && auth.profile.role.isAdmin;
    final editor =
        auth is AuthAuthenticated && auth.profile.role.isManagerOrAbove;
    return Scaffold(
      body: WorkspaceContent(
        child: Column(
          children: [
            Padding(
              padding: workspacePadding(context).copyWith(bottom: 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WorkspaceHeader(
                    title: 'Vị trí lưu trữ',
                    description: 'Tra cứu khu, dãy, kệ và ô chứa hàng.',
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
                            builder: (_) =>
                                const InventoryEditDialog(isLocation: true),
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
                        labelText: 'Tìm khu, dãy, kệ, ô hoặc mã vạch',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) => setState(() => query = v),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: AsyncPanel(
                value: ref.watch(locationControllerProvider),
                onRetry: () => ref.invalidate(locationControllerProvider),
                builder: (locations) {
                  final filtered = locations
                      .where(
                        (l) => '${l.displayLabel} ${l.locationBarcode}'
                            .toLowerCase()
                            .contains(query.toLowerCase()),
                      )
                      .toList();
                  return Column(
                    children: [
                      Padding(
                        padding: workspacePadding(context)
                            .copyWith(top: 0, bottom: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${filtered.length} vị trí',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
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
                                          filtered.map((l) => l.id),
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
                                        final selectedLocations = locations
                                            .where(
                                              (l) => selectedIds.contains(l.id),
                                            )
                                            .map(LabelItem.fromLocation)
                                            .toList();
                                        if (selectedLocations.isEmpty) return;
                                        BatchLabelPrintDialog.show(
                                          context,
                                          items: selectedLocations,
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
                            ? Center(
                                child: Padding(
                                  padding: workspacePadding(context),
                                  child: const Text(
                                    'Chưa có vị trí phù hợp. Hãy đổi từ khóa tìm kiếm.',
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: EdgeInsets.symmetric(
                                  horizontal: workspacePadding(context).left,
                                ),
                                separatorBuilder: (_, _) =>
                                    const Divider(height: 1),
                                itemCount: filtered.length,
                                itemBuilder: (context, index) {
                                  final l = filtered[index];
                                  final selected = selectedIds.contains(l.id);
                                  return ListTile(
                                    minVerticalPadding: 12,
                                    leading: selectionMode
                                        ? Checkbox(
                                            value: selected,
                                            onChanged: (checked) =>
                                                setState(() {
                                                  if (checked ?? false) {
                                                    selectedIds.add(l.id);
                                                  } else {
                                                    selectedIds.remove(l.id);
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
                                              borderRadius:
                                                  BorderRadius.circular(9),
                                            ),
                                            child: Icon(
                                              Icons.location_on_outlined,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onPrimaryContainer,
                                            ),
                                          ),
                                    title: Text(
                                      l.displayLabel,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    subtitle: Text(
                                      'Mã vị trí ${l.locationBarcode}\nSức chứa ${l.maxCapacityKg == null ? "Chưa cung cấp" : "${l.maxCapacityKg} kg"}',
                                    ),
                                    isThreeLine: true,
                                    onTap: selectionMode
                                        ? () => setState(() {
                                            if (selected) {
                                              selectedIds.remove(l.id);
                                            } else {
                                              selectedIds.add(l.id);
                                            }
                                          })
                                        : () => LabelPreviewDialog.show(
                                            context,
                                            item: LabelItem.fromLocation(l),
                                          ),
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
                                                      item:
                                                          LabelItem.fromLocation(
                                                            l,
                                                          ),
                                                    ),
                                                icon: const Icon(
                                                  Icons.qr_code_2,
                                                ),
                                              ),
                                              if (editor)
                                                PopupMenuButton<String>(
                                                  enabled: !busy,
                                                  tooltip: 'Thao tác vị trí',
                                                  onSelected: (action) async {
                                                    if (action == 'edit') {
                                                      await showDialog<void>(
                                                        context: context,
                                                        builder: (_) =>
                                                            InventoryEditDialog(
                                                              isLocation: true,
                                                              location: l,
                                                            ),
                                                      );
                                                      return;
                                                    }
                                                    if (!await ConfirmDialog.show(
                                                      context,
                                                      title: 'Xóa vị trí?',
                                                      content: 'Chỉ được xóa vị trí không có tồn và tham chiếu. Backend phải xác nhận điều kiện này.',
                                                      isDestructive: true,
                                                    )) {
                                                      return;
                                                    }
                                                    if (!mounted) return;
                                                    setState(() => busy = true);
                                                    final result = await ref
                                                        .read(
                                                          maintainInventoryProvider,
                                                        )
                                                        .deleteLocation(
                                                          l.id,
                                                          auth.profile.role,
                                                        );
                                                    if (!mounted) return;
                                                    setState(
                                                      () => busy = false,
                                                    );
                                                    result.fold(
                                                      (f) =>
                                                          ScaffoldMessenger.of(
                                                            context,
                                                          ).showSnackBar(
                                                            SnackBar(
                                                              content: Text(
                                                                f.message,
                                                              ),
                                                            ),
                                                          ),
                                                      (_) {
                                                        ref.invalidate(
                                                          locationControllerProvider,
                                                        );
                                                        ScaffoldMessenger.of(
                                                          context,
                                                        ).showSnackBar(
                                                          const SnackBar(
                                                            content: Text(
                                                              'Đã xóa vị trí.',
                                                            ),
                                                          ),
                                                        );
                                                      },
                                                    );
                                                  },
                                                  itemBuilder: (_) => [
                                                    const PopupMenuItem(
                                                      value: 'edit',
                                                      child: Text('Sửa'),
                                                    ),
                                                    if (admin)
                                                      const PopupMenuItem(
                                                        value: 'delete',
                                                        child: Text('Xóa'),
                                                      ),
                                                  ],
                                                ),
                                            ],
                                          ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
