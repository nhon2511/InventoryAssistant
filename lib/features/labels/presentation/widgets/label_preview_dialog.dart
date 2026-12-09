import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/core/widgets/barcode_view.dart';
import 'package:smart_wms/core/widgets/qr_code_view.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';
import 'package:smart_wms/features/labels/presentation/services/label_print_service.dart';

/// Modal preview and print/export dialog for a single product or location label.
class LabelPreviewDialog extends StatefulWidget {
  const LabelPreviewDialog({required this.item, super.key, this.printService});

  final LabelItem item;
  final LabelPrintService? printService;

  static Future<void> show(
    BuildContext context, {
    required LabelItem item,
    LabelPrintService? printService,
  }) => showDialog<void>(
    context: context,
    builder: (_) => LabelPreviewDialog(item: item, printService: printService),
  );

  @override
  State<LabelPreviewDialog> createState() => _LabelPreviewDialogState();
}

class _LabelPreviewDialogState extends State<LabelPreviewDialog> {
  late final LabelPrintService _service =
      widget.printService ?? LabelPrintService();
  LabelCodeMode _mode = LabelCodeMode.both;
  LabelPaperFormat _paper = LabelPaperFormat.standardSingle;
  bool _busy = false;

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.item.code));
    if (!mounted) return;
    _showMessage('Đã sao chép mã: ${widget.item.code}');
  }

  Future<void> _exportPng({required bool isQr}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final filename = await _service.exportPng(widget.item, isQr: isQr);
      if (mounted) _showMessage('Đã xuất ảnh $filename');
    } on LabelPrintException catch (e) {
      if (mounted) _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _print() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final completed = await _service.printSingleLabel(
        widget.item,
        mode: _mode,
        paper: _paper,
      );
      if (mounted && !completed) {
        _showMessage('Đã hủy thao tác in nhãn.');
      }
    } on LabelPrintException catch (e) {
      if (mounted) _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _service.shareSingleLabelPdf(
        widget.item,
        mode: _mode,
        paper: _paper,
      );
    } on LabelPrintException catch (e) {
      if (mounted) _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final symbology = BarcodeParser.resolveRenderSymbology(widget.item.code);
    final supportsBarcode = symbology != LabelBarcodeSymbology.unsupported;
    final symbologyLabel = switch (symbology) {
      LabelBarcodeSymbology.ean13 => 'EAN-13',
      LabelBarcodeSymbology.ean8 => 'EAN-8',
      LabelBarcodeSymbology.code128 => 'Code 128',
      LabelBarcodeSymbology.unsupported => 'Chỉ hỗ trợ QR',
    };

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.item.entityType == LabelEntityType.product
                          ? 'Nhãn QR & Barcode sản phẩm'
                          : 'Nhãn QR & Barcode vị trí kho',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: _busy ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                widget.item.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                widget.item.subtitle,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (widget.item.secondaryLine != null &&
                  widget.item.secondaryLine!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  widget.item.secondaryLine!,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mã định danh ($symbologyLabel)',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            widget.item.code,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _copyCode,
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Sao chép'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in const [
                    (LabelCodeMode.both, 'Cả hai'),
                    (LabelCodeMode.qrOnly, 'QR Code'),
                    (LabelCodeMode.barcodeOnly, 'Barcode'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: _mode == entry.$1,
                      onSelected: _busy
                          ? null
                          : (selected) {
                              if (selected) {
                                setState(() => _mode = entry.$1);
                              }
                            },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    if (_mode == LabelCodeMode.both ||
                        _mode == LabelCodeMode.qrOnly)
                      QrCodeView(data: widget.item.code, size: 170),
                    if (_mode == LabelCodeMode.both) const SizedBox(height: 12),
                    if (_mode == LabelCodeMode.both ||
                        _mode == LabelCodeMode.barcodeOnly)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: BarcodeView(data: widget.item.code, height: 82),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<LabelPaperFormat>(
                initialValue: _paper,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Khổ giấy in nhãn',
                ),
                items: const [
                  DropdownMenuItem(
                    value: LabelPaperFormat.standardSingle,
                    child: Text('Nhãn chuẩn (105 × 148 mm)'),
                  ),
                  DropdownMenuItem(
                    value: LabelPaperFormat.thermal100x150,
                    child: Text('Nhãn nhiệt (100 × 150 mm)'),
                  ),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _paper = value);
                      },
              ),
              if (_busy) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _exportPng(isQr: true),
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('Tải PNG QR'),
                  ),
                  if (supportsBarcode)
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _exportPng(isQr: false),
                      icon: const Icon(Icons.barcode_reader),
                      label: const Text('Tải PNG Barcode'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _sharePdf,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Tải PDF'),
                  ),
                  FilledButton.icon(
                    onPressed: _busy ? null : _print,
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('In nhãn'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
