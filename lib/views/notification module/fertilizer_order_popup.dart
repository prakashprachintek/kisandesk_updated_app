import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../fertilizers/fertilizer_api_service.dart';
import '../services/user_session.dart';

/// A fertilizer (Agri Inputs) order push. These never ring: they show the
/// order's products and total. Recognised by a `type` mentioning
/// fertilizer, a `products` list in the data, or "fertilizer" in the
/// title/body.
class FertilizerOrderPush {
  final String orderId;
  final String title;
  final String body;
  final String customerName;
  final List<FertilizerPushLine> lines;
  final double? total;
  final String farmerId;

  /// Status update on an existing order (not a new order).
  final bool isUpdate;

  const FertilizerOrderPush({
    this.isUpdate = false,
    required this.orderId,
    required this.title,
    required this.body,
    required this.customerName,
    required this.lines,
    required this.total,
    required this.farmerId,
  });

  static String _text(Map<String, dynamic> data, String? title, String? body) =>
      '${title ?? ''} ${body ?? ''} ${data['title'] ?? ''} ${data['body'] ?? ''}';

  /// Order code in the push text, e.g. "KD100162" from "Your order
  /// KD100162 is out for delivery with Guru".
  static String codeIn(String text) =>
      RegExp(r'\b([A-Z]{2,}\d{4,})\b').firstMatch(text)?.group(1) ?? '';

  /// An update on the user's own order ("Your order … is out for
  /// delivery / delivered / cancelled …") — never a request to accept.
  static bool isOwnOrderUpdate(Map<String, dynamic> data,
      {String? title, String? body}) {
    final t = _text(data, title, body).toLowerCase();
    if (t.contains('new request') || t.contains('booking request')) {
      return false;
    }
    return t.contains('your order') ||
        RegExp(r'out for delivery|delivered|dispatched|shipped|order placed')
            .hasMatch(t);
  }

  /// Shown with order details and never rung: fertilizer orders, and any
  /// update on the user's own order.
  static bool matches(Map<String, dynamic> data,
      {String? title, String? body}) {
    final type = '${data['type'] ?? ''}'.toLowerCase();
    if (type.contains('fertili')) return true;
    if (data['products'] != null) return true;
    final text = _text(data, title, body).toLowerCase();
    if (text.contains('fertili') || text.contains('agri input')) return true;
    return isOwnOrderUpdate(data, title: title, body: body);
  }

  factory FertilizerOrderPush.fromData(Map<String, dynamic> data,
      {String? title, String? body}) {
    String text(List<String> keys) {
      for (final k in keys) {
        final v = data[k];
        if (v != null && '$v'.trim().isNotEmpty && '$v' != 'null') {
          return '$v'.trim();
        }
      }
      return '';
    }

    // FCM data values are strings, so a list arrives JSON-encoded.
    var products = data['products'];
    if (products is String) {
      try {
        products = jsonDecode(products);
      } catch (_) {}
    }
    final lines = <FertilizerPushLine>[
      if (products is List)
        for (final p in products.whereType<Map>())
          FertilizerPushLine.fromMap(p.cast<String, dynamic>()),
    ];

    final total = double.tryParse(
        text(['total_amount', 'totalAmount', 'amount', 'total']));
    return FertilizerOrderPush(
      orderId: text(['order_id', 'orderId', 'order_code', 'orderCode'])
              .isNotEmpty
          ? text(['order_id', 'orderId', 'order_code', 'orderCode'])
          : codeIn(_text(data, title, body)),
      title: (title ?? '').trim().isNotEmpty ? title!.trim() : text(['title']),
      body: (body ?? '').trim().isNotEmpty ? body!.trim() : text(['body']),
      customerName: text(['farmer_name', 'farmerName', 'customer_name']),
      lines: lines,
      total: total ??
          (lines.isEmpty
              ? null
              : lines.fold<double>(0, (s, l) => s + l.lineTotal)),
      farmerId: text(['farmerId', 'farmer_id', 'userId', 'user_id']),
      isUpdate: isOwnOrderUpdate(data, title: title, body: body),
    );
  }

  /// Short tray text, e.g. "2 items · ₹290".
  String get summary {
    final parts = <String>[
      if (lines.isNotEmpty) '${lines.length} item${lines.length == 1 ? '' : 's'}',
      if (total != null) '₹${total!.toStringAsFixed(0)}',
    ];
    return parts.isEmpty ? body : parts.join(' · ');
  }
}

class FertilizerPushLine {
  final String name;
  final String unit;
  final num quantity;
  final double price;

  const FertilizerPushLine(this.name, this.unit, this.quantity, this.price);

  double get lineTotal => price * quantity;

  factory FertilizerPushLine.fromMap(Map<String, dynamic> m) {
    final product = m['product'] is Map ? m['product'] as Map : const {};
    String s(Object? v) => v == null || '$v' == 'null' ? '' : '$v'.trim();
    final qty = num.tryParse(s(m['quantity'])) ?? 1;
    final price = double.tryParse(s(m['price'] ??
            m['sell_price'] ??
            product['sell_price'])) ??
        0;
    final unit = [
      s(m['product_quantity'] ?? product['product_quantity']),
      s(m['product_unit'] ?? product['product_unit']),
    ].where((e) => e.isNotEmpty).join(' ');
    return FertilizerPushLine(
      s(m['product_name'] ?? m['name'] ?? product['product_name']).isEmpty
          ? 'Product'
          : s(m['product_name'] ?? m['name'] ?? product['product_name']),
      unit,
      qty,
      price,
    );
  }
}

/// Order details for a fertilizer order push: product list and total.
/// When the push has no product list but names the farmer and order, the
/// order is loaded from the farmer's orders.
class FertilizerOrderPopup extends StatefulWidget {
  final FertilizerOrderPush order;
  const FertilizerOrderPopup({super.key, required this.order});

  @override
  State<FertilizerOrderPopup> createState() => _FertilizerOrderPopupState();
}

class _FertilizerOrderPopupState extends State<FertilizerOrderPopup> {
  late List<FertilizerPushLine> _lines = widget.order.lines;
  late double? _total = widget.order.total;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final o = widget.order;
    if (o.lines.isEmpty && _farmerId.isNotEmpty && o.orderId.isNotEmpty) {
      _load();
    }
  }

  /// The push's farmer, or — for an update on your own order — you.
  String get _farmerId => widget.order.farmerId.isNotEmpty
      ? widget.order.farmerId
      : (UserSession.userId ?? '');

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final orders = (await FertilizerApiService()
              .fetchFertilizerOrders(_farmerId))
          .results;
      final match = orders.where((o) =>
          o.orderId == widget.order.orderId || o.id == widget.order.orderId);
      if (match.isNotEmpty) {
        final o = match.first;
        _lines = [
          for (final p in o.products)
            FertilizerPushLine(p.product.productName, p.product.unit,
                num.tryParse(p.quantity) ?? 1, p.product.sell),
        ];
        _total = double.tryParse('${o.amount}') ??
            _lines.fold<double>(0, (s, l) => s + l.lineTotal);
      }
    } catch (e) {
      debugPrint('Fertilizer order lookup failed: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    const green = Color(0xFF14634F);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
      title: Row(
        children: [
          const CircleAvatar(
            radius: 18,
            backgroundColor: Color(0xFFE6F2EE),
            child: Icon(Icons.shopping_bag_outlined, color: green, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  o.title.isNotEmpty
                      ? o.title
                      : (o.isUpdate ? 'Order_update' : 'New_fertilizer_order')
                          .tr(),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
                if (o.orderId.isNotEmpty || o.customerName.isNotEmpty)
                  Text(
                    [o.orderId, o.customerName]
                        .where((e) => e.isNotEmpty)
                        .join(' · '),
                    style:
                        const TextStyle(fontSize: 12.5, color: Colors.black54),
                  ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (o.body.isNotEmpty) ...[
                    Text(o.body, style: const TextStyle(fontSize: 14)),
                    if (_lines.isNotEmpty) const SizedBox(height: 12),
                  ],
                  if (_lines.isNotEmpty)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _lines.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 14),
                        itemBuilder: (_, i) {
                          final l = _lines[i];
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(l.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    Text(
                                      [
                                        if (l.unit.isNotEmpty) l.unit,
                                        '${l.quantity} × ₹${l.price.toStringAsFixed(0)}',
                                      ].join(' · '),
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.black54),
                                    ),
                                  ],
                                ),
                              ),
                              Text('₹${l.lineTotal.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                            ],
                          );
                        },
                      ),
                    ),
                  if (_total != null) ...[
                    const Divider(height: 22, thickness: 1.2),
                    Row(
                      children: [
                        Expanded(
                          child: Text('Total_Amount'.tr(),
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w700)),
                        ),
                        Text('₹${_total!.toStringAsFixed(0)}',
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: green)),
                      ],
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('OK'.tr(),
              style:
                  const TextStyle(color: green, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
