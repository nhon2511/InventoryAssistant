import 'package:flutter/material.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';
import 'package:smart_wms/features/labels/presentation/services/label_pdf_generator.dart';
import 'package:smart_wms/features/labels/presentation/services/label_print_service.dart';

/// Dialog for configuring copy counts and exporting/printing a batch of labels.
class BatchLabelPrintDialog extends StatefulWidget {
  const BatchLabelPrintDialog({
    required this.initialItems,
    super.key,
    this.printService,
  });

  final List<LabelItem> initialItems;
  final LabelPrintService? printService;

  static Future<void> show(
    BuildContext context, {
    required List<LabelItem> items,
    LabelPrintService? printService,
  }) => showDialog<void>(
    context: context,
    builder: (_) =>
        BatchLabelPrintDialog(initialItems: items, printService: printService),
  );

  @override
  State<BatchLabelPrintDialog> createState() => _BatchLabelPrintDialogState();
}

class _BatchLabelPrintDialogState extends State<BatchLabelPrintDialog> {
  late final LabelPrintService _service =
      widget.printService ?? LabelPrintService();
  late final List<BatchLabelEntry> _entries = widget.initialItems
      .map((item) => BatchLabelEntry(item: item))
      .toList();
  LabelCodeMode _mode = LabelCodeMode.both;
  LabelPaperFormat _paper = LabelPaperFormat.a4Grid;
  bool _busy = false;

  void _updateCopies(int index, int delta) {
    final next = (_entries[index].copies + delta).clamp(1, 99);
    setState(() {
      _entries[index] = _entries[index].copyWith(copies: next);
    });
  }

  void _removeAt(int index) {
    setState(() => _entries.removeAt(index));
  }

  Future<void> _printBatch() async {
    if (_busy || _entries.isEmpty) return;
    setState(() => _busy = true);
    try {
      final ok = await _service.printBatchLabels(
        _entries,
        mode: _mode,
        paper: _paper,
      );
      if (mounted && !ok) {
        _showMessage('Đã hủy in nhãn hàng loạt.');
      }
    } on LabelPrintException catch (e) {
      if (mounted) _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_busy || _entries.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _service.shareBatchLabelsPdf(_entries, mode: _mode, paper: _paper);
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
    final totalLabels = _entries.fold<int>(0, (sum, e) => sum + e.copies);
    final totalPages = LabelPdfGenerator.calculatePageCount(
      _entries,
      paper: _paper,
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'In nhãn hàng loạt',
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
              const SizedBox(height: 10),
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
              const SizedBox(height: 12),
              DropdownButtonFormField<LabelPaperFormat>(
                initialValue: _paper,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Định dạng trang in',
                ),
                items: const [
                  DropdownMenuItem(
                    value: LabelPaperFormat.a4Grid,
                    child: Text('Khổ A4 nhiều nhãn (8 nhãn/trang)'),
                  ),
                  DropdownMenuItem(
                    value: LabelPaperFormat.thermal100x150,
                    child: Text('Nhãn nhiệt cuộn (100 × 150 mm)'),
                  ),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _paper = value);
                      },
              ),
              const SizedBox(height: 12),
              Flexible(
                child: _entries.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('Chưa có nhãn nào được chọn.'),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _entries.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final entry = _entries[index];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              entry.item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${entry.item.code} · ${entry.item.subtitle}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Giảm số bản',
                                  onPressed: _busy || entry.copies <= 1
                                      ? null
                                      : () => _updateCopies(index, -1),
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                                Text(
                                  '${entry.copies}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                IconButton(
                                  tooltip: 'Tăng số bản',
                                  onPressed: _busy || entry.copies >= 99
                                      ? null
                                      : () => _updateCopies(index, 1),
                                  icon: const Icon(Icons.add_circle_outline),
                                ),
                                IconButton(
                                  tooltip: 'Bỏ khỏi danh sách',
                                  onPressed: _busy
                                      ? null
                                      : () => _removeAt(index),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (_busy) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
              const Divider(height: 20),
              Text(
                'Tổng $totalLabels nhãn · $totalPages trang',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => Navigator.pop(context),
                    child: const Text('Đóng'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy || _entries.isEmpty ? null : _sharePdf,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Tải / Chia sẻ PDF'),
                  ),
                  FilledButton.icon(
                    onPressed: _busy || _entries.isEmpty ? null : _printBatch,
                    icon: const Icon(Icons.print_outlined),
                    label: const Text('In hàng loạt'),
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
