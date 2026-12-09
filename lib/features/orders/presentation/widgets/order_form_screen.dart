import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/core/utils/ocr_text_extractor.dart';
import 'package:smart_wms/core/utils/typedefs.dart';
import 'package:smart_wms/core/widgets/async_panel.dart';
import 'package:smart_wms/core/widgets/confirm_dialog.dart';
import 'package:smart_wms/core/widgets/workspace_layout.dart';
import 'package:smart_wms/features/auth/presentation/controllers/auth_controller.dart';
import 'package:smart_wms/features/auth/presentation/states/auth_state.dart';
import 'package:smart_wms/features/inbound/domain/entities/warehouse_order.dart';
import 'package:smart_wms/features/inbound/presentation/controllers/batch_scanner_controller.dart';
import 'package:smart_wms/features/inbound/presentation/widgets/camera_scan_dialog.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/inventory_workspace_controller.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/location_controller.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/product_controller.dart';
import 'package:smart_wms/features/orders/domain/usecases/order_workspace_usecase.dart';
import 'package:smart_wms/features/orders/presentation/controllers/order_workspace_controller.dart';
import 'package:uuid/uuid.dart';

/// Also used for editable AI draft previews. Nothing is saved on entry.
class OrderFormScreen extends ConsumerStatefulWidget {
  const OrderFormScreen({
    required this.type,
    super.key,
    this.initialItems = const [],
    this.initialNote,
  });
  final OrderType type;
  final List<WarehouseOrderItem> initialItems;
  final String? initialNote;
  @override
  ConsumerState<OrderFormScreen> createState() => _OrderFormScreenState();
}

class OrderExitGuard {
  Future<bool> Function()? confirm;
}

final orderExitGuardProvider = Provider<OrderExitGuard>(
  (ref) => OrderExitGuard(),
);

Future<bool> confirmOrderExit(BuildContext context) async =>
    await ProviderScope.containerOf(context)
        .read(orderExitGuardProvider)
        .confirm
        ?.call() ??
    true;

class _OrderFormScreenState extends ConsumerState<OrderFormScreen> {
  final form = GlobalKey<FormState>();
  late final TextEditingController note;
  late final List<_Line> lines;
  final requestId = const Uuid().v4();
  bool busy = false;
  ({String actorId, FutureEither<WarehouseOrder> Function() send})? pendingSave;
  bool get editingLocked => busy || pendingSave != null;
  bool submitted = false;
  String? error;
  late final OrderExitGuard exitGuard;
  late final String initialFingerprint;
  bool leaveAllowed = false;
  String get fingerprint =>
      '${note.text}|${lines.map((line) => '${line.productId}:${line.locationId}:${line.inventoryItemId}:${line.autoAllocateLots}:${line.quantity.text}:${line.lotNumber.text}:${line.expiryDate.text}').join('|')}';
  Future<bool> confirmExit() async {
    if (leaveAllowed) return true;
    if (busy) return false;
    if (fingerprint == initialFingerprint && widget.initialItems.isEmpty) {
      return true;
    }
    final confirmed = await ConfirmDialog.show(
      context,
      title: pendingSave == null
          ? 'Rời phiếu chưa lưu?'
          : 'Rời phiếu đang chờ xác minh?',
      content: pendingSave == null ? 'Các thay đổi chưa lưu sẽ bị bỏ.' : 'Phiếu có thể đã được lưu. Hãy kiểm tra danh sách phiếu trước khi tạo lại.',
      confirmText: 'Rời phiếu',
      cancelText: 'Tiếp tục nhập',
    );
    if (confirmed) leaveAllowed = true;
    return confirmed;
  }

  @override
  void initState() {
    super.initState();
    note = TextEditingController(text: widget.initialNote);
    lines = widget.initialItems.isEmpty
        ? [_Line()]
        : widget.initialItems
              .map(
                (i) => _Line(
                  productId: i.productId,
                  locationId: i.locationId,
                  quantity: i.expectedQuantity.toString(),
                  lotNumber: i.lotNumber ?? '',
                  expiryDate: i.expiryDate == null
                      ? ''
                      : DateFormat('dd/MM/yyyy').format(i.expiryDate!),
                ),
              )
              .toList();
    initialFingerprint = fingerprint;
    exitGuard = ref.read(orderExitGuardProvider)..confirm = confirmExit;
  }

  @override
  void dispose() {
    exitGuard.confirm = null;
    note.dispose();
    for (final line in lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final products = ref.watch(productControllerProvider);
    final locations = ref.watch(locationControllerProvider);
    final stock = ref.watch(stockSnapshotProvider);
    final available = ref.watch(orderWorkflowRepositoryProvider).available;
    return Scaffold(
      bottomNavigationBar: SafeArea(
        top: false,
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: busy ? null : cancel,
                      child: const Text('Hủy'),
                    ),
                    FilledButton.icon(
                      onPressed:
                          busy ||
                              auth is! AuthAuthenticated ||
                              (pendingSave == null &&
                                  (!products.hasValue || !locations.hasValue))
                          ? null
                          : save,
                      icon: busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined, size: 20),
                      label: Text(
                        busy
                            ? 'Đang lưu...'
                            : pendingSave != null
                            ? 'Thử lưu lại cùng yêu cầu'
                            : available
                            ? 'Xác nhận lưu nháp'
                            : 'Kiểm tra phiếu nháp',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      body: AsyncPanel(
        value: products,
        onRetry: () => ref.invalidate(productControllerProvider),
        builder: (ps) => AsyncPanel(
          value: locations,
          onRetry: () => ref.invalidate(locationControllerProvider),
          builder: (ls) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Form(
                key: form,
                autovalidateMode: submitted
                    ? AutovalidateMode.always
                    : AutovalidateMode.disabled,
                child: ListView(
                  padding: workspacePadding(context),
                  children: [
                    WorkspaceHeader(
                      title: widget.type == OrderType.inbound
                          ? 'Tạo phiếu nhập'
                          : 'Tạo phiếu xuất',
                      description: 'Lập phiếu nháp và kiểm tra các dòng hàng trước khi lưu.',
                      actions: [
                        OutlinedButton.icon(
                          onPressed: editingLocked
                              ? null
                              : () => scanIntoOrder(ps),
                          icon: const Icon(Icons.qr_code_scanner),
                          label: const Text('Quét mã'),
                        ),
                      ],
                    ),
                    Text(
                      'Thông tin phiếu',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: note,
                      enabled: !editingLocked,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Ghi chú (tùy chọn)',
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Sản phẩm',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Lưu nháp không làm thay đổi tồn kho. Kiểm tra các dòng hàng trước khi xác nhận.',
                    ),
                    if (!available)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Chức năng lưu phiếu hiện chưa sẵn sàng. Bạn vẫn có thể kiểm tra thông tin đã nhập.',
                        ),
                      ),
                    for (var index = 0; index < lines.length; index++)
                      lineCard(lines[index], index, ps, ls),
                    OutlinedButton.icon(
                      onPressed: editingLocked
                          ? null
                          : () => setState(() => lines.add(_Line())),
                      icon: const Icon(Icons.add),
                      label: const Text('Thêm dòng hàng'),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${lines.length} dòng hàng',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    ...unitSummary(ps),
                    const SizedBox(height: 16),
                    if (widget.type == OrderType.outbound && !stock.hasValue)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Chưa có dữ liệu tồn để kiểm tra xuất vượt tồn. Hãy tải lại tồn kho trước khi xử lý phiếu.',
                          ),
                          if (stock.hasError)
                            TextButton(
                              onPressed: () =>
                                  ref.invalidate(stockSnapshotProvider),
                              child: const Text('Thử tải tồn kho lại'),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget lineCard(
    _Line line,
    int index,
    List<Product> products,
    List<Location> locations,
  ) => Card(
    key: line.key,
    margin: const EdgeInsets.symmetric(vertical: 8),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Dòng ${index + 1}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Xóa dòng',
                onPressed: editingLocked
                    ? null
                    : () => setState(() {
                        lines.remove(line);
                        line.dispose();
                      }),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final fields = <Widget>[
                DropdownButtonFormField<String>(
                  initialValue: products.any((p) => p.id == line.productId)
                      ? line.productId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Sản phẩm *'),
                  items: products
                      .map(
                        (p) => DropdownMenuItem(
                          value: p.id,
                          child: Text(
                            '${p.sku} · ${p.name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: editingLocked
                      ? null
                      : (v) => setState(() {
                          line
                            ..productId = v
                            ..inventoryItemId = null;
                          if (widget.type == OrderType.outbound) {
                            line.lotNumber.clear();
                            line.expiryDate.clear();
                          }
                        }),
                  menuMaxHeight: 320,
                  validator: (v) => v == null ? 'Chọn sản phẩm' : null,
                ),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue:
                            locations.any((l) => l.id == line.locationId)
                            ? line.locationId
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Vị trí *',
                        ),
                        items: locations
                            .map(
                              (l) => DropdownMenuItem(
                                value: l.id,
                                child: Text(l.displayLabel),
                              ),
                            )
                            .toList(),
                        onChanged: editingLocked
                            ? null
                            : (v) => setState(() {
                                line
                                  ..locationId = v
                                  ..inventoryItemId = null;
                                if (widget.type == OrderType.outbound) {
                                  line.lotNumber.clear();
                                  line.expiryDate.clear();
                                }
                              }),
                        menuMaxHeight: 320,
                        validator: (v) => v == null ? 'Chọn vị trí' : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: IconButton.outlined(
                        tooltip: 'Quét mã vị trí',
                        onPressed: editingLocked
                            ? null
                            : () => _scanLocationForLine(line, locations),
                        icon: const Icon(Icons.qr_code_scanner),
                      ),
                    ),
                  ],
                ),

                TextFormField(
                  controller: line.quantity,
                  enabled: !editingLocked,
                  onChanged: (_) => setState(() {}),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Số lượng *'),
                  validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                      ? 'Nhập số nguyên lớn hơn 0'
                      : null,
                ),
              ];
              final lotAndExpiry = LayoutBuilder(
                builder: (context, metadataConstraints) {
                  final lotField = TextFormField(
                    controller: line.lotNumber,
                    enabled: !editingLocked,
                    decoration: const InputDecoration(
                      labelText: 'Số lô (tùy chọn)',
                    ),
                  );
                  final expiryField = TextFormField(
                    controller: line.expiryDate,
                    enabled: !editingLocked,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: 'Hạn sử dụng (tùy chọn)',
                      hintText: 'dd/MM/yyyy',
                      suffixIcon: IconButton(
                        tooltip: 'Chọn hạn sử dụng',
                        onPressed: editingLocked
                            ? null
                            : () => selectExpiryDate(line),
                        icon: const Icon(Icons.calendar_month_outlined),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) return null;
                      return _tryParseExpiryDate(value) == null
                          ? 'Chọn ngày hợp lệ'
                          : null;
                    },
                  );
                  if (metadataConstraints.maxWidth < 560) {
                    return Column(
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: editingLocked
                                ? null
                                : () => parseLabelForLine(line),
                            icon: const Icon(Icons.document_scanner_outlined),
                            label: const Text('Nhập số lô từ văn bản nhãn'),
                          ),
                        ),
                        lotField,
                        const SizedBox(height: 12),
                        expiryField,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextButton.icon(
                        onPressed: editingLocked
                            ? null
                            : () => parseLabelForLine(line),
                        icon: const Icon(Icons.document_scanner_outlined),
                        label: const Text('Nhập số lô từ văn bản nhãn'),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: lotField),
                          const SizedBox(width: 12),
                          Expanded(child: expiryField),
                        ],
                      ),
                    ],
                  );
                },
              );
              final unit =
                  products
                      .where((p) => p.id == line.productId)
                      .firstOrNull
                      ?.unit ??
                  '—';
              if (constraints.maxWidth >= 800) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 4, child: fields[0]),
                        const SizedBox(width: 16),
                        Expanded(flex: 3, child: fields[1]),
                        const SizedBox(width: 16),
                        Expanded(flex: 2, child: fields[2]),
                        const SizedBox(width: 16),
                        SizedBox(
                          width: 70,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Text(unit),
                          ),
                        ),
                      ],
                    ),
                    if (widget.type == OrderType.inbound) ...[
                      const SizedBox(height: 12),
                      lotAndExpiry,
                    ],
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final field in fields) ...[
                    field,
                    const SizedBox(height: 16),
                  ],
                  Text('Đơn vị: $unit'),
                  if (widget.type == OrderType.inbound) ...[
                    const SizedBox(height: 12),
                    lotAndExpiry,
                  ],
                ],
              );
            },
          ),
          if (widget.type == OrderType.outbound) outboundLotSelector(line),
        ],
      ),
    ),
  );
  List<InventoryItem> stockChoices(_Line line) =>
      (ref.read(stockSnapshotProvider).value ?? <InventoryItem>[])
          .where(
            (item) =>
                item.productId == line.productId &&
                item.locationId == line.locationId &&
                OrderWorkspaceUseCase.isLotEligible(item, DateTime.now()) &&
                item.quantityAvailable > 0,
          )
          .toList();

  InventoryItem? selectedStock(_Line line) {
    final items = stockChoices(line);
    if (line.inventoryItemId != null) {
      return items.where((item) => item.id == line.inventoryItemId).firstOrNull;
    }
    final lot = line.lotNumber.text.trim();
    final expiry = _tryParseExpiryDate(line.expiryDate.text);
    final matches = items.where(
      (item) =>
          (lot.isEmpty || item.lotNumber == lot) &&
          (expiry == null ||
              (item.expiryDate != null &&
                  DateUtils.isSameDay(item.expiryDate, expiry))),
    );
    return matches.length == 1 ? matches.first : null;
  }

  Widget outboundLotSelector(_Line line) {
    final items = stockChoices(line);
    return Column(
      children: [
        SwitchListTile(
          title: const Text('Tự động phân bổ LOT (FEFO)'),
          subtitle: const Text(
            'Ưu tiên HSD gần nhất còn hợp lệ; LOT không HSD dùng sau. Server kiểm lại tồn khi duyệt.',
          ),
          value: line.autoAllocateLots,
          onChanged: editingLocked
              ? null
              : (value) => setState(() {
                  line
                    ..autoAllocateLots = value
                    ..inventoryItemId = null;
                }),
        ),
        if (!line.autoAllocateLots)
          DropdownButtonFormField<String>(
            key: ValueKey((line.productId, line.locationId, items.length)),
            initialValue: selectedStock(line)?.id,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Lô tồn kho *'),
            items: items
                .map(
                  (item) => DropdownMenuItem(
                    value: item.id,
                    child: Text(
                      '${item.lotNumber ?? "Không lô"} · HSD ${item.expiryDate == null ? "—" : DateFormat("dd/MM/yyyy").format(item.expiryDate!)} · Còn ${item.quantityAvailable}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            validator: (_) => selectedStock(line) == null
                ? 'Chọn lô tồn kho còn khả dụng.'
                : null,
            onChanged: editingLocked
                ? null
                : (id) => setState(() => line.inventoryItemId = id),
          ),
      ],
    );
  }

  List<Widget> unitSummary(List<Product> products) {
    final totals = <String, int>{};
    for (final line in lines) {
      final product = products.where((p) => p.id == line.productId).firstOrNull;
      final quantity = int.tryParse(line.quantity.text) ?? 0;
      if (product != null && quantity > 0) {
        totals.update(
          product.unit,
          (value) => value + quantity,
          ifAbsent: () => quantity,
        );
      }
    }
    return [
      for (final entry in totals.entries) Text('${entry.value} ${entry.key}'),
    ];
  }

  Future<void> cancel() async {
    if (await confirmExit() && mounted) {
      leaveAllowed = true;
      context.go(widget.type == OrderType.inbound ? '/inbound' : '/outbound');
    }
  }

  Future<void> selectExpiryDate(_Line line) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _tryParseExpiryDate(line.expiryDate.text) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Chọn hạn sử dụng',
    );
    if (selected == null || !mounted) return;
    setState(() {
      line.expiryDate.text = DateFormat('dd/MM/yyyy').format(selected);
    });
  }

  DateTime? _tryParseExpiryDate(String value) {
    if (value.trim().isEmpty) return null;
    for (final format in [
      'dd/MM/yyyy',
      'd/M/yyyy',
      'dd-MM-yyyy',
      'd-M-yyyy',
      'dd.MM.yyyy',
      'd.M.yyyy',
      'dd/MM/yy',
      'd/M/yy',
    ]) {
      try {
        return DateFormat(format).parseStrict(value.trim());
      } on FormatException {
        continue;
      }
    }
    return DateTime.tryParse(value.trim());
  }

  Future<void> parseLabelForLine(_Line line) async {
    final values = await context.push<Map<String, String>>(
      '/ocr-scan',
      extra: 'inbound-line',
    );
    if (!mounted || values == null || !lines.contains(line)) return;
    final rawExpiry = values['expiryDate'];
    final parsedExpiry = rawExpiry == null
        ? null
        : OcrTextExtractor.parseExpiryDate(rawExpiry);
    setState(() {
      final lot = values['lotNumber'];
      if (lot != null) line.lotNumber.text = lot;
      if (parsedExpiry != null) {
        line.expiryDate.text = DateFormat('dd/MM/yyyy').format(parsedExpiry);
      }
    });
    if (rawExpiry != null && parsedExpiry == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã nhận số lô. Hãy chọn lại hạn sử dụng bằng lịch.'),
        ),
      );
    }
  }

  Future<void> _scanLocationForLine(
    _Line line,
    List<Location> locations,
  ) async {
    String? code;
    if (CameraScanDialog.supported) {
      code = await showDialog<String>(
        context: context,
        builder: (_) => const CameraScanDialog(),
      );
    } else {
      final controller = TextEditingController();
      code = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Quét / nhập mã vị trí'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Mã vị trí (ví dụ: LOC-A010101)',
            ),
            onSubmitted: (value) => Navigator.pop(dialogContext, value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: const Text('Áp dụng'),
            ),
          ],
        ),
      );
      controller.dispose();
    }
    if (!mounted || code == null || code.trim().isEmpty) return;

    final trimmed = code.trim();
    final match = locations
        .where((l) => l.locationBarcode == trimmed)
        .firstOrNull;
    if (match == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Không tìm thấy vị trí có mã $trimmed.')),
        );
      return;
    }

    setState(() {
      line
        ..locationId = match.id
        ..inventoryItemId = null;
      if (widget.type == OrderType.outbound) {
        line.lotNumber.clear();
        line.expiryDate.clear();
      }
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Đã chọn vị trí ${match.displayLabel}.')),
      );
  }

  Future<void> scanIntoOrder(List<Product> products) async {
    ref.read(batchScannerControllerProvider.notifier).reset();
    final scanned = await context.push<Map<String, int>>(
      '/batch-scan',
      extra: 'order-scan',
    );
    if (!mounted || scanned == null || scanned.isEmpty) return;

    final unresolved = <String>[];
    var applied = false;
    setState(() {
      for (final entry in scanned.entries) {
        final product = products
            .where((candidate) => candidate.barcode == entry.key)
            .firstOrNull;
        if (product == null) {
          unresolved.add('Mã ${entry.key} không có trong danh mục.');
          continue;
        }
        final matchingLines = lines
            .where((line) => line.productId == product.id)
            .toList();
        if (matchingLines.length > 1) {
          unresolved.add(
            '${product.name} có nhiều dòng; hãy nhập số lượng theo dòng.',
          );
          continue;
        }
        final line =
            matchingLines.singleOrNull ??
            lines.where((line) => line.isEmpty).firstOrNull ??
            _Line();
        if (!lines.contains(line)) lines.add(line);
        line.productId = product.id;
        final current = int.tryParse(line.quantity.text) ?? 0;
        line.quantity.text = (current + entry.value).toString();
        applied = true;
      }
    });
    if (!mounted) return;
    final message = [
      if (applied) 'Đã thêm mã sản phẩm vào phiếu. Kiểm tra vị trí từng dòng.',
      ...unresolved,
    ].join(' ');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> save() async {
    if (busy) return;
    final auth = ref.read(authControllerProvider);
    if (auth is! AuthAuthenticated) return;
    final pending = pendingSave;
    if (pending != null) {
      if (auth.profile.id != pending.actorId) {
        setState(
          () => error = 'Hãy đăng nhập lại bằng tài khoản đã gửi phiếu.',
        );
        return;
      }
      await submit(pending.send, pending.actorId);
      return;
    }
    setState(() => submitted = true);
    if (lines.isEmpty) {
      setState(() => error = 'Thêm ít nhất một dòng sản phẩm.');
      return;
    }
    if (!(form.currentState?.validate() ?? false)) {
      final invalid = lines
          .where(
            (line) =>
                line.productId == null ||
                line.locationId == null ||
                (int.tryParse(line.quantity.text) ?? 0) <= 0,
          )
          .firstOrNull;
      final fieldContext = invalid?.key.currentContext;
      if (fieldContext != null) {
        await Scrollable.ensureVisible(fieldContext, alignment: .1);
      }
      return;
    }
    final products = ref.read(productControllerProvider).value ?? [];
    final items = lines
        .map(
          (line) => WarehouseOrderItem(
            id: const Uuid().v4(),
            orderId: '',
            productId: line.productId ?? '',
            locationId: line.locationId,
            lotNumber: widget.type == OrderType.outbound
                ? line.autoAllocateLots
                      ? null
                      : selectedStock(line)?.lotNumber
                : line.lotNumber.text.trim().isNotEmpty
                ? line.lotNumber.text.trim()
                : null,
            expiryDate: widget.type == OrderType.outbound
                ? line.autoAllocateLots
                      ? null
                      : selectedStock(line)?.expiryDate
                : _tryParseExpiryDate(line.expiryDate.text),
            productName: products
                .where((p) => p.id == line.productId)
                .firstOrNull
                ?.name,
            expectedQuantity: int.parse(line.quantity.text),
            actualQuantity: 0,
            autoAllocateLots:
                widget.type == OrderType.outbound && line.autoAllocateLots,
          ),
        )
        .toList();
    final workspace = ref.read(orderWorkspaceProvider);
    final stock = ref.read(stockSnapshotProvider).value;
    final savedNote = note.text.trim();
    await submit(
      () => workspace.save(
        type: widget.type,
        profile: auth.profile,
        items: items,
        requestId: requestId,
        stock: stock,
        note: savedNote,
      ),
      auth.profile.id,
    );
  }

  Future<void> submit(
    FutureEither<WarehouseOrder> Function() send,
    String actorId,
  ) async {
    setState(() {
      busy = true;
      error = null;
    });
    final result = await send();
    if (!mounted) return;
    result.fold(
      (f) => setState(() {
        busy = false;
        final available = ref.read(orderWorkflowRepositoryProvider).available;
        final status = f.statusCode;
        if (available &&
            (f is NetworkFailure ||
                (f is ServerFailure &&
                    (status == null || status == 408 || status >= 500)))) {
          pendingSave ??= (actorId: actorId, send: send);
        }
        error = pendingSave != null
            ? 'Chưa xác nhận được kết quả lưu. Thông tin phiếu vẫn được giữ. '
                  'Hãy thử lưu lại cùng yêu cầu hoặc kiểm tra danh sách phiếu.'
            : available
            ? f.message
            : 'Chức năng lưu phiếu hiện chưa sẵn sàng. Thông tin đã nhập vẫn được giữ lại.';
      }),
      (order) {
        leaveAllowed = true;
        ref.invalidate(ordersProvider(widget.type));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã lưu phiếu nháp. Tồn kho chưa thay đổi.'),
          ),
        );
        context.go(
          '${widget.type == OrderType.inbound ? "/inbound" : "/outbound"}/${order.id}',
        );
      },
    );
  }
}

class _Line {
  _Line({
    this.productId,
    this.locationId,
    String quantity = '',
    String lotNumber = '',
    String expiryDate = '',
  }) : quantity = TextEditingController(text: quantity),
       lotNumber = TextEditingController(text: lotNumber),
       expiryDate = TextEditingController(text: expiryDate);
  String? productId;
  String? locationId;
  String? inventoryItemId;
  bool autoAllocateLots = false;
  final TextEditingController quantity;
  final TextEditingController lotNumber;
  final TextEditingController expiryDate;
  final key = GlobalKey();
  bool get isEmpty =>
      productId == null &&
      locationId == null &&
      inventoryItemId == null &&
      !autoAllocateLots &&
      quantity.text.trim().isEmpty &&
      lotNumber.text.trim().isEmpty &&
      expiryDate.text.trim().isEmpty;
  void dispose() {
    quantity.dispose();
    lotNumber.dispose();
    expiryDate.dispose();
  }
}
