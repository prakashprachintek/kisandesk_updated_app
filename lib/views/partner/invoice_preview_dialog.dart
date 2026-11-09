import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../../src/shared/presentation/widgets/app_message_dialog.dart';
import '../services/bluetooth_printer_service.dart';
import 'fpo_agro_partner_home_page.dart';
import 'invoice_receipt_builder.dart';
import 'sales_entry_model.dart';

/// Blank margin, in printed dots (8 dots = 1mm), on each side of the receipt
/// text, inside the image width set by [ReceiptPaperSize.dotWidth]. Keeps the
/// rightmost column (Amount) clear of the image's edge. The font is sized from
/// what's left over, so a line of text always fits inside these margins.
const double _kReceiptSidePadding = 16;

/// Shows a receipt-styled preview of a [SalesEntry]'s invoice, with a
/// "Print via Bluetooth" action that sends the same content (as ESC/POS
/// bytes) to a paired thermal printer.
class InvoicePreviewDialog extends StatefulWidget {
  final SalesEntry entry;

  const InvoicePreviewDialog({super.key, required this.entry});

  @override
  State<InvoicePreviewDialog> createState() => _InvoicePreviewDialogState();
}

class _InvoicePreviewDialogState extends State<InvoicePreviewDialog> {
  bool _isPrinting = false;
  final _receiptCaptureKey = GlobalKey();
  /// Receipts always print on 80mm paper and are always auto-cut.
  static const _paperSize = ReceiptPaperSize.mm80;

  /// Bold monospace, sized so one full line ([ReceiptPaperSize.lineWidth]
  /// characters) spans the paper's printable width — measured rather than
  /// assumed, since glyph widths differ between devices' monospace fonts.
  TextStyle _receiptTextStyle() {
    const base = TextStyle(
      fontFamily: 'monospace',
      fontWeight: FontWeight.bold,
      height: 1.3,
      color: Colors.black,
    );
    final painter = TextPainter(
      text: TextSpan(
        text: 'M' * _paperSize.lineWidth,
        style: base.copyWith(fontSize: 10),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    // Leave the receipt's side padding clear, plus 4 dots spare so a full
    // line never wraps due to rounding.
    final available = _paperSize.dotWidth - 2 * _kReceiptSidePadding - 4;
    return base.copyWith(fontSize: 10 * available / painter.width);
  }

  /// Logo at the top left with the store name and tagline beside it.
  /// `receipt_logo.png` is a small pre-thresholded black/white copy of the
  /// app logo's emblem — the full-colour logo would print as one solid
  /// black shape on thermal paper.
  Widget _buildReceiptHeader() {
    final bodySize = _receiptTextStyle().fontSize!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Image.asset(
            'assets/receipt_logo.png',
            // Drawn at its native size so every pixel maps to one dot.
            width: 112,
            height: 112,
            filterQuality: FilterQuality.none,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  InvoiceReceiptBuilder.storeName,
                  style: TextStyle(
                    fontSize: bodySize * 2.2,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                    height: 1.1,
                  ),
                ),
                Text(
                  InvoiceReceiptBuilder.storeTagline,
                  style: _receiptTextStyle(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<PrinterDevice?> _pickDevice(List<PrinterDevice> devices) {
    return showDialog<PrinterDevice>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(tr('Select_Printer')),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: devices.length,
            itemBuilder: (_, i) => ListTile(
              leading: const Icon(Icons.print_outlined, color: kFpoBrandColor),
              title: Text(devices[i].name.isEmpty ? devices[i].macAddress : devices[i].name),
              subtitle: Text(devices[i].macAddress),
              onTap: () => Navigator.of(dialogContext).pop(devices[i]),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr('Cancel')),
          ),
        ],
      ),
    );
  }

  /// Renders the on-screen receipt widget to a bitmap and encodes it as
  /// ESC/POS raster-image bytes. Used instead of ESC/POS text commands
  /// because the target printer hardware does not reliably interpret
  /// text-mode commands, but raster images are near-universally supported.
  ///
  /// The receipt widget is laid out exactly [ReceiptPaperSize.dotWidth]
  /// logical pixels wide, so capturing at `pixelRatio: 1.0` maps 1 logical
  /// pixel to 1 printed dot with no separate DPI scaling math needed.
  Future<List<int>> _captureReceiptAsEscPosBytes() async {
    final boundary = _receiptCaptureKey.currentContext!.findRenderObject()
        as RenderRepaintBoundary;
    final uiImage = await boundary.toImage(pixelRatio: 1.0);
    final byteData =
        await uiImage.toByteData(format: ui.ImageByteFormat.png);
    final pngBytes = byteData!.buffer.asUint8List();
    final decodedImage = img.decodePng(pngBytes)!;
    return InvoiceReceiptBuilder.buildImageEscPosBytes(
      decodedImage,
      paperSize: _paperSize,
    );
  }

  Future<void> _print({bool forcePickDevice = false}) async {
    setState(() => _isPrinting = true);
    try {
      final permitted = await BluetoothPrinterService.requestPermissions();
      if (!permitted) {
        if (!mounted) return;
        await showAppMessageDialog(context,
            message: tr('Bluetooth_permission_required'), isError: true);
        return;
      }

      final bluetoothOn = await PrintBluetoothThermal.bluetoothEnabled;
      if (!bluetoothOn) {
        if (!mounted) return;
        await showAppMessageDialog(context,
            message: tr('Please_turn_on_bluetooth'), isError: true);
        return;
      }

      final devices = await BluetoothPrinterService.getPairedDevices();
      if (devices.isEmpty) {
        if (!mounted) return;
        await showAppMessageDialog(context,
            message: tr('No_paired_printer_found'), isError: true);
        return;
      }

      PrinterDevice? device;
      if (!forcePickDevice) {
        final lastMac = await BluetoothPrinterService.getLastPrinterMac();
        if (lastMac != null) {
          for (final d in devices) {
            if (d.macAddress == lastMac) {
              device = d;
              break;
            }
          }
        }
      }
      device ??= devices.length == 1
          ? devices.first
          : await _pickDevice(devices);
      if (device == null) return;

      final bytes = await _captureReceiptAsEscPosBytes();
      final success = await BluetoothPrinterService.printBytes(
        macAddress: device.macAddress,
        bytes: bytes,
      );

      if (!mounted) return;
      if (success) {
        await showAppMessageDialog(context,
            title: tr('Success'), message: tr('Invoice_printed_successfully'));
      } else {
        await showAppMessageDialog(context,
            message: tr('Failed_to_print_invoice'), isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      await showAppMessageDialog(context,
          message: tr('Failed_to_print_invoice'), isError: true);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Invoice'),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed:
                      _isPrinting ? null : () => Navigator.of(context).pop(),
                  tooltip: tr('Close'),
                  icon: const Icon(Icons.close),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: SingleChildScrollView(
                  // Shrinks the on-screen preview to fit the dialog so no
                  // edge is cut off. This only scales how it's displayed:
                  // the RepaintBoundary below still captures at the full
                  // printer-dot width.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: RepaintBoundary(
                      key: _receiptCaptureKey,
                      // The receipt is sized in printer dots, so the
                      // phone's system font-size setting must not scale
                      // it — a larger setting made every line wider than
                      // the paper and cut off the Amount column.
                      child: MediaQuery.withNoTextScaling(
                        child: Container(
                          width: _paperSize.dotWidth.toDouble(),
                          color: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: _kReceiptSidePadding, vertical: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildReceiptHeader(),
                              Text(
                                InvoiceReceiptBuilder.buildPreviewText(
                                    widget.entry,
                                    paperSize: _paperSize,
                                    withHeader: false),
                                softWrap: false,
                                style: _receiptTextStyle(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isPrinting ? null : () => _print(),
                    // Long-press picks a different paired printer, now
                    // that there's no separate Change Printer button.
                    onLongPress: _isPrinting
                        ? null
                        : () => _print(forcePickDevice: true),
                    style: ElevatedButton.styleFrom(backgroundColor: kFpoBrandColor),
                    icon: _isPrinting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.print_outlined, color: Colors.white),
                    label: Text(tr('Print_via_Bluetooth'),
                        style: const TextStyle(color: Colors.white)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
