import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wms/app/router/route_names.dart';
import 'package:smart_wms/core/preview/preview_mode.dart';
import 'package:smart_wms/core/widgets/scanner_back_button.dart';
import 'package:smart_wms/core/widgets/workspace_layout.dart';
import 'package:smart_wms/features/inbound/presentation/widgets/camera_scan_dialog.dart';
import 'package:smart_wms/features/inventory/domain/usecases/read_inventory_usecase.dart';
import 'package:smart_wms/features/inventory/presentation/controllers/inventory_workspace_controller.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';
import 'package:smart_wms/features/labels/presentation/widgets/label_preview_dialog.dart';

class BarcodeLookupScreen extends ConsumerStatefulWidget {
  const BarcodeLookupScreen({super.key});
  @override
  ConsumerState<BarcodeLookupScreen> createState() =>
      _BarcodeLookupScreenState();
}

class _BarcodeLookupScreenState extends ConsumerState<BarcodeLookupScreen> {
  final input = TextEditingController();
  bool busy = false;
  String? error;
  BarcodeLookupOutcome? outcome;
  String source = 'Nhập thủ công';
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const ScannerBackButton(fallback: '/batch-scan'),
      title: const Text('Tra mã hàng'),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: ListView(
          padding: workspacePadding(context),
          children: [
            const Text(
              'Tra cứu sản phẩm hoặc vị trí kho qua repository. Tra mã không ghi nhận nhập/xuất hoặc thay đổi tồn.',
            ),
            const SizedBox(height: 20),
            TextField(
              controller: input,
              readOnly: busy,
              onChanged: (_) => setState(() {
                source = 'Nhập thủ công';
                outcome = null;
                error = null;
              }),
              decoration: const InputDecoration(
                labelText: 'Mã vạch / QR sản phẩm hoặc vị trí',
                prefixIcon: Icon(Icons.qr_code),
              ),
              onSubmitted: (_) {
                if (!busy) lookup();
              },
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: busy ? null : lookup,
                  child: Text(busy ? 'Đang tra...' : 'Tra mã thủ công'),
                ),
                OutlinedButton.icon(
                  onPressed: busy || !CameraScanDialog.supported
                      ? null
                      : () async {
                          final code = await showDialog<String>(
                            context: context,
                            builder: (_) => const CameraScanDialog(),
                          );
                          if (code != null && mounted) {
                            input.text = code;
                            source = 'Camera';
                            await lookup();
                          }
                        },
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Camera'),
                ),
                if (ref.watch(frontendPreviewProvider)) ...[
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () {
                            input.text = '893000000001';
                            source = 'Mô phỏng (fixture)';
                            lookup();
                          },
                    child: const Text('Mô phỏng mã mẫu'),
                  ),
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () {
                            input.text = 'LOC-A010101';
                            source = 'Mô phỏng vị trí (fixture)';
                            lookup();
                          },
                    child: const Text('Mô phỏng vị trí mẫu'),
                  ),
                ],
                TextButton(
                  onPressed: () => context.push('/ocr-scan'),
                  child: const Text('OCR / số lô'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Nguồn: $source'),
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Column(
                children: [
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(onPressed: lookup, child: const Text('Thử lại')),
                ],
              ),
            if (outcome case BarcodeLookupProduct(:final product))
              Card(
                child: ListTile(
                  title: Text(product.name),
                  subtitle: Text(
                    '${product.sku} · ${product.unit}\nMã vạch: ${product.barcode}',
                  ),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Xem mã QR & in nhãn',
                        onPressed: () => LabelPreviewDialog.show(
                          context,
                          item: LabelItem.fromProduct(product),
                        ),
                        icon: const Icon(Icons.qr_code_2),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () => context.pushNamed(
                    RouteNames.productDetail,
                    pathParameters: {'productId': product.id},
                  ),
                ),
              ),
            if (outcome case BarcodeLookupLocation(:final location))
              Card(
                child: ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: Text(location.displayLabel),
                  subtitle: Text(
                    'Khu ${location.zoneCode} · Dãy ${location.aisleCode} · Kệ ${location.rackCode} · Ô ${location.binCode}\nMã vị trí: ${location.locationBarcode}',
                  ),
                  isThreeLine: true,
                  trailing: IconButton(
                    tooltip: 'Xem mã QR & in nhãn',
                    onPressed: () => LabelPreviewDialog.show(
                      context,
                      item: LabelItem.fromLocation(location),
                    ),
                    icon: const Icon(Icons.qr_code_2),
                  ),
                  onTap: () => LabelPreviewDialog.show(
                    context,
                    item: LabelItem.fromLocation(location),
                  ),
                ),
              ),
            if (outcome case BarcodeLookupAmbiguous(
              :final product,
              :final location,
            ))
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Cảnh báo trùng mã định danh: mã này khớp cả sản phẩm "${product.name}" và vị trí "${location.displayLabel}". Không thể tự động xác định đối tượng.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
            if (!busy && error == null && outcome == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Nhập hoặc quét mã để xem kết quả.'),
              ),
          ],
        ),
      ),
    ),
  );
  Future<void> lookup() async {
    if (busy) return;
    final code = input.text.trim();
    if (code.isEmpty) {
      setState(() {
        error = 'Vui lòng nhập mã vạch.';
        outcome = null;
      });
      return;
    }
    setState(() {
      busy = true;
      error = null;
      outcome = null;
    });
    try {
      final result = await ref.read(readInventoryProvider).lookupAny(code);
      if (!mounted) return;
      switch (result) {
        case BarcodeLookupProduct():
        case BarcodeLookupLocation():
        case BarcodeLookupAmbiguous():
          setState(() => outcome = result);
        case BarcodeLookupNotFound():
          setState(
            () => error = 'Không tìm thấy sản phẩm hoặc vị trí theo mã này.',
          );
        case BarcodeLookupError(:final failure):
          setState(
            () => error = switch (failure.statusCode) {
              404 => 'Không tìm thấy sản phẩm hoặc vị trí theo mã này.',
              400 => 'Mã không hợp lệ. Kiểm tra mã rồi thử lại.',
              401 => 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
              403 => 'Bạn không có quyền tra cứu mã.',
              _ => 'Không tra được mã. Kiểm tra kết nối rồi thử lại.',
            },
          );
      }
    } on Exception {
      if (mounted) {
        setState(() => error = 'Không tra được mã. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
