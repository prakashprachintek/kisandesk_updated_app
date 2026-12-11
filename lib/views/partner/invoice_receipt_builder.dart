import 'dart:convert';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart' as epu;
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';

import '../services/user_session.dart';
import 'sales_entry_model.dart';

/// Thermal paper widths the receipt can be laid out for. [dotWidth] is the
/// printable width in dots at the standard 203dpi; [lineWidth] is how many
/// monospace characters go on one line. The preview sizes its font so
/// that many characters fill the full [dotWidth], so fewer characters per
/// line means bigger printed text — 80mm uses 42 rather than a
/// proportional 48 to get noticeably larger, easier-to-read text.
///
/// 80mm uses 464 dots rather than the nominal 576. A raster image prints from
/// the left and anything past the printer's real limit is dropped, and a test
/// print on a printer rated at 576 dots stopped at roughly 473-484 dots (41 of
/// 42 characters at a 512-dot layout). 464 clears that limit, and on a printer
/// that really prints 576 it just leaves extra blank space on the right.
///
/// [dotWidth] must stay a multiple of 8. The print library's raster conversion
/// (esc_pos_utils_plus 2.0.4) blanks the image data for any other width.
enum ReceiptPaperSize {
  mm58(dotWidth: 384, lineWidth: 32),
  mm80(dotWidth: 464, lineWidth: 42);

  const ReceiptPaperSize({required this.dotWidth, required this.lineWidth});

  final int dotWidth;
  final int lineWidth;
}

/// Builds the receipt/invoice content for a [SalesEntry] — both a plain
/// monospace preview string (for on-screen display) and the equivalent
/// ESC/POS byte stream (for an actual Bluetooth thermal printer) — from
/// the same field layout, so what's shown on screen matches what prints.
///
/// There is no GST/tax tracked anywhere in the order data, so the receipt
/// only shows Subtotal (sum of line amounts) and, if non-zero, Discount —
/// no invented tax figure. There's likewise no store UPI ID anywhere in
/// the app, so no payment QR code is included.
class InvoiceReceiptBuilder {
  /// Header and support details come from the logged-in partner's store
  /// (the `verify_otp` login response). Falls back to "KisanDesk" only if
  /// the store has no name, so the header is never blank; a missing
  /// address or phone just leaves that line out.
  static String get storeName => UserSession.storeName ?? 'KisanDesk';
  static String? get storeAddress => UserSession.storeAddress;
  static String? get _supportLine {
    final phone = UserSession.storePhone;
    return phone == null ? null : 'Customer Support: $phone';
  }
  static const String _returnNote =
      'Note: Receipt is mandatory for return/exchange. Any product '
      'purchased can be returned/exchanged within 10 days of purchase.';

  static String formatDate(String rawDate) {
    final parsed = DateTime.tryParse(rawDate);
    if (parsed == null) return rawDate;
    return DateFormat('dd-MM-yyyy').format(parsed);
  }

  static double subtotal(SalesEntry entry) =>
      entry.products.fold(0.0, (sum, line) => sum + line.lineAmount);

  static double total(SalesEntry entry) {
    final value = subtotal(entry) - entry.discount;
    return value < 0 ? 0 : value;
  }

  static String _center(String text, int lineWidth) {
    if (text.length >= lineWidth) return text.substring(0, lineWidth);
    final padding = (lineWidth - text.length) ~/ 2;
    return '${' ' * padding}$text';
  }

  static String _divider(int lineWidth) => '-' * lineWidth;

  /// Word-wraps [text] to lines of at most [lineWidth] characters (a word
  /// longer than a whole line is hard-split).
  static List<String> _wrap(String text, int lineWidth) {
    final lines = <String>[];
    var current = '';
    for (var word in text.split(' ')) {
      while (word.length > lineWidth) {
        if (current.isNotEmpty) {
          lines.add(current);
          current = '';
        }
        lines.add(word.substring(0, lineWidth));
        word = word.substring(lineWidth);
      }
      if (current.isEmpty) {
        current = word;
      } else if (current.length + 1 + word.length <= lineWidth) {
        current = '$current $word';
      } else {
        lines.add(current);
        current = word;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  static String _twoCol(String left, String right, int lineWidth) {
    final space = lineWidth - left.length - right.length;
    return '$left${' ' * (space < 1 ? 1 : space)}$right';
  }

  /// Product | Qty | Rate | Amount columns, adding up to [lineWidth]: a
  /// one-space gap, then Qty (4) and Rate (7) both left-aligned so each
  /// sits right after the column before it, then a right-aligned Amount
  /// (9) against the right edge — 21 in all, leaving the product name the
  /// rest (21 on 80mm). A name longer than its column wraps onto further
  /// lines instead of being cut off, with the numbers on the first line.
  static List<String> _productRows(
      String product, String qty, String rate, String amt, int lineWidth) {
    final nameWidth = lineWidth - 21;
    final nameLines = _wrap(product, nameWidth);
    final first = nameLines.isEmpty ? '' : nameLines.first;
    return [
      '${first.padRight(nameWidth)} ${qty.padRight(4)}'
          '${rate.padRight(7)}${amt.padLeft(9)}',
      ...nameLines.skip(1),
    ];
  }

  /// Plain-text version for the on-screen preview — rendered in a
  /// monospace font so columns line up the same way the printed receipt's
  /// fixed-width characters do.
  ///
  /// Amounts use "Rs." rather than the ₹ sign: the device's monospace font
  /// has no ₹ glyph, and the wider fallback glyph pushes the rest of the
  /// line past the paper's right edge.
  ///
  /// [withHeader] false leaves out the store name/address lines, for when
  /// the caller draws its own header above the text.
  static String buildPreviewText(SalesEntry entry,
      {ReceiptPaperSize paperSize = ReceiptPaperSize.mm80,
      bool withHeader = true}) {
    final w = paperSize.lineWidth;
    final buffer = StringBuffer();
    if (withHeader) {
      _wrap(storeName, w).map((l) => _center(l, w)).forEach(buffer.writeln);
      final address = storeAddress;
      if (address != null) {
        _wrap(address, w).map((l) => _center(l, w)).forEach(buffer.writeln);
      }
    }
    buffer.writeln(_divider(w));

    // Date sits at the top right, on the same line as the bill number
    // when both fit.
    final bill =
        entry.billNumber.isEmpty ? '' : 'Bill No: ${entry.billNumber}';
    final date = 'Date: ${formatDate(entry.date)}';
    if (bill.isNotEmpty && bill.length + 1 + date.length <= w) {
      buffer.writeln(_twoCol(bill, date, w));
    } else {
      buffer.writeln(date.padLeft(w));
      if (bill.isNotEmpty) buffer.writeln(bill);
    }
    buffer.writeln();
    _wrap('Customer: ${entry.farmerName}', w).forEach(buffer.writeln);
    _wrap('Mobile: ${entry.farmerPhone}', w).forEach(buffer.writeln);
    buffer.writeln();
    buffer.writeln(_productRows('Product', 'Qty', 'Rate', 'Amount', w).first);
    buffer.writeln(_divider(w));
    for (final line in entry.products) {
      _productRows(
        line.displayName,
        line.quantity.toStringAsFixed(0),
        line.sellPrice.toStringAsFixed(0),
        line.lineAmount.toStringAsFixed(0),
        w,
      ).forEach(buffer.writeln);
    }
    buffer.writeln(_divider(w));
    buffer.writeln(_twoCol('Subtotal', subtotal(entry).toStringAsFixed(0), w));
    if (entry.discount > 0) {
      buffer.writeln(
          _twoCol('Discount', '-${entry.discount.toStringAsFixed(0)}', w));
    }
    buffer.writeln(_divider(w));
    buffer.writeln(
        _twoCol('TOTAL', 'Rs. ${total(entry).toStringAsFixed(0)}', w));
    buffer.writeln();
    if (entry.paymentMode.isNotEmpty) {
      _wrap('Payment: ${entry.paymentMode}', w).forEach(buffer.writeln);
      buffer.writeln();
    }
    final support = _supportLine;
    if (support != null) {
      _wrap(support, w).map((l) => _center(l, w)).forEach(buffer.writeln);
    }
    buffer.writeln(_divider(w));
    buffer.write(_wrap(_returnNote, w).join('\n'));
    return buffer.toString();
  }

  /// ESC/POS byte stream for an actual thermal printer.
  ///
  /// Deliberately bare-minimum: just the ESC @ reset command followed by
  /// the same plain text as the on-screen preview, with no bold/center/
  /// double-size/codepage-selection commands at all. Some cheap/no-name
  /// printers (confirmed on real hardware while building this) silently
  /// drop an entire print job when sent a font or codepage command their
  /// firmware doesn't recognize, even though the write itself reports
  /// success — this avoids that whole class of command entirely in favor
  /// of the widest possible compatibility, at the cost of not being able
  /// to bold/center/enlarge anything.
  static Future<List<int>> buildEscPosBytes(SalesEntry entry) async {
    const escInit = [0x1b, 0x40]; // ESC @

    // The printer's font only supports single-byte characters — swap the
    // rupee sign for plain text and encode as Latin-1, replacing any
    // other non-Latin-1 characters (e.g. a farmer's name in Kannada
    // script) with '?' rather than crashing the whole print job over one
    // unsupported character.
    final text = buildPreviewText(entry).replaceAll('₹', 'Rs.');
    final bodyBytes = const Latin1Codec(allowInvalid: true).encode(text);

    return [
      ...escInit,
      ...bodyBytes,
      0x0a, 0x0a, 0x0a, // trailing feed, to clear the print head for tearing
    ];
  }

  /// ESC/POS byte stream for printing the receipt as a rendered bitmap
  /// (GS v 0 raster-image command) instead of as text commands.
  ///
  /// Text-mode ESC/POS printing was proven on real hardware (a generic
  /// "Nsoft" branded 58mm thermal printer) to connect and report a
  /// successful write, yet never produce any physical output — a class of
  /// cheap/no-name printer firmware that only reliably implements the
  /// raster-image command. Sending the receipt as a bitmap sidesteps the
  /// printer's text/font/codepage handling entirely.
  ///
  /// [image] must already be sized to the printer's dot-width
  /// ([ReceiptPaperSize.dotWidth]) — see the capture width in
  /// invoice_preview_dialog.dart.
  ///
  /// The image is converted to pure black/white first, treating anything
  /// darker than near-white as black. The library's own conversion cuts at
  /// 50% grey, which drops the soft anti-aliased edges of rendered text and
  /// leaves thin, faint strokes on paper.
  ///
  /// [autoCut] appends a feed plus a full-cut command (GS V 0) for printers
  /// with an auto cutter; printers without one ignore it.
  static Future<List<int>> buildImageEscPosBytes(
    img.Image image, {
    ReceiptPaperSize paperSize = ReceiptPaperSize.mm80,
    bool autoCut = true,
  }) async {
    img.luminanceThreshold(image, threshold: 0.8);
    final profile = await epu.CapabilityProfile.load();
    final generator = epu.Generator(
      paperSize == ReceiptPaperSize.mm80
          ? epu.PaperSize.mm80
          : epu.PaperSize.mm58,
      profile,
    );
    return [
      ...generator.reset(),
      // Left, not the library's default of center: centering shifts an image
      // narrower than the print head to the right, toward the side that clips.
      ...generator.imageRaster(image, align: epu.PosAlign.left),
      ...(autoCut ? generator.cut() : generator.feed(2)),
    ];
  }
}
