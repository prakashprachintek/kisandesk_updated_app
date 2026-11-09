import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../src/shared/presentation/widgets/app_message_dialog.dart';
import '../services/api_config.dart';
import 'fpo_agro_partner_home_page.dart';

/// One product line within an order, as returned by
/// `fertilizer/get_fertilizer_order_by_id` — distinct shape from
/// `SalesProductLine` (this endpoint includes the actually-charged
/// `price`/`cost_price`/`profit` per line, alongside the product's own
/// catalog `mrp_price`/`sell_price`).
class FertilizerOrderProductLine {
  final String productName;
  final double quantity;
  final double price;
  final double mrpPrice;
  final String unit;

  const FertilizerOrderProductLine({
    required this.productName,
    required this.quantity,
    required this.price,
    required this.mrpPrice,
    required this.unit,
  });

  double get lineAmount => quantity * price;

  factory FertilizerOrderProductLine.fromJson(Map<String, dynamic> json) {
    final product = json['product'] as Map<String, dynamic>? ?? {};
    return FertilizerOrderProductLine(
      productName: (product['product_name'] ?? '').toString(),
      quantity: double.tryParse('${json['quantity'] ?? 0}') ?? 0,
      price: double.tryParse('${json['price'] ?? 0}') ?? 0,
      mrpPrice: double.tryParse('${product['mrp_price'] ?? 0}') ?? 0,
      unit: (product['product_unit'] ?? '').toString(),
    );
  }
}

/// Full order detail, as returned by `fertilizer/get_fertilizer_order_by_id`.
class FertilizerOrderDetail {
  final String id;
  final String orderId;
  final String billNumber;
  final double amount;
  final double amountPaid;
  final double creditAmount;
  final String creditStatus;
  final String paymentMode;
  final String status;
  final double discount;
  final String createdAt;
  final String farmerName;
  final String farmerId;
  final String farmerPhone;
  final String farmerVillage;
  final List<FertilizerOrderProductLine> products;

  const FertilizerOrderDetail({
    required this.id,
    required this.orderId,
    required this.billNumber,
    required this.amount,
    required this.amountPaid,
    required this.creditAmount,
    required this.creditStatus,
    required this.paymentMode,
    required this.status,
    required this.discount,
    required this.createdAt,
    required this.farmerName,
    required this.farmerId,
    required this.farmerPhone,
    required this.farmerVillage,
    required this.products,
  });

  factory FertilizerOrderDetail.fromJson(Map<String, dynamic> json) {
    final rawProducts = json['products'] as List<dynamic>?;
    return FertilizerOrderDetail(
      id: (json['_id'] ?? '').toString(),
      orderId: (json['order_id'] ?? '').toString(),
      billNumber: (json['bill_number'] ?? '').toString(),
      amount: double.tryParse('${json['amount'] ?? 0}') ?? 0,
      amountPaid: double.tryParse('${json['amount_paid'] ?? 0}') ?? 0,
      creditAmount: double.tryParse('${json['credit_amount'] ?? 0}') ?? 0,
      creditStatus: (json['credit_status'] ?? '').toString(),
      paymentMode: (json['payment_mode'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      discount: double.tryParse('${json['discount'] ?? 0}') ?? 0,
      createdAt: (json['created_at'] ?? '').toString(),
      farmerName: (json['farmer_name'] ?? '').toString(),
      farmerId: (json['farmer_id'] ?? '').toString(),
      farmerPhone: (json['farmer_phone'] ?? '').toString(),
      farmerVillage: (json['farmer_village'] ?? '').toString(),
      products: rawProducts == null
          ? const []
          : rawProducts
              .map((p) => FertilizerOrderProductLine.fromJson(
                  p as Map<String, dynamic>))
              .toList(),
    );
  }
}

/// Shows a single order's full details and, if it still has an
/// outstanding credit balance, a textbox to record a payment against it
/// via `fertilizer/repay_order_credit`.
class OrderDetailPage extends StatefulWidget {
  final String orderId;

  const OrderDetailPage({super.key, required this.orderId});

  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  FertilizerOrderDetail? _order;
  bool _isLoading = true;
  String? _error;

  final _paymentController = TextEditingController();
  bool _isSubmittingPayment = false;

  @override
  void initState() {
    super.initState();
    _fetchOrder();
  }

  @override
  void dispose() {
    _paymentController.dispose();
    super.dispose();
  }

  Future<void> _fetchOrder() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/fertilizer/get_fertilizer_order_by_id"),
        headers: KD.headers,
        body: jsonEncode({"orderId": widget.orderId}),
      );

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data["status"] == "success") {
        setState(() {
          _order = FertilizerOrderDetail.fromJson(
              data["results"] as Map<String, dynamic>);
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = data["message"]?.toString() ?? tr('Something_went_wrong');
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = tr('Please_check_your_internet_connection');
        _isLoading = false;
      });
    }
  }

  Future<void> _submitPayment() async {
    final order = _order;
    if (order == null) return;

    final amount = double.tryParse(_paymentController.text.trim());
    if (amount == null || amount <= 0) {
      await showAppMessageDialog(context,
          message: tr('Please_enter_a_valid_amount'), isError: true);
      return;
    }
    if (amount > order.creditAmount) {
      await showAppMessageDialog(context,
          message: tr('Amount_cannot_exceed_credit_due'), isError: true);
      return;
    }

    setState(() => _isSubmittingPayment = true);
    try {
      final response = await http.post(
        Uri.parse("${KD.api}/fertilizer/repay_order_credit"),
        headers: KD.headers,
        body: jsonEncode({
          "orderId": order.id,
          "farmerId": order.farmerId,
          "amount": amount,
        }),
      );

      final data = jsonDecode(response.body);
      if (!mounted) return;

      if (response.statusCode == 200 && data["status"] == "success") {
        _paymentController.clear();
        await showAppMessageDialog(context,
            title: tr('Success'), message: tr('Payment_recorded_successfully'));
        if (!mounted) return;
        await _fetchOrder();
      } else {
        final message = data["message"]?.toString() ??
            (response.statusCode >= 500
                ? tr('Server_error,_please_try_again_later')
                : tr('Update_failed'));
        await showAppMessageDialog(context, message: message, isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      await showAppMessageDialog(context,
          message: tr('Please_check_your_internet_connection'), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmittingPayment = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(tr('Order_Details'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: TextStyle(color: Colors.grey[700])),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _fetchOrder,
                        style: ElevatedButton.styleFrom(
                            backgroundColor: kFpoBrandColor),
                        child: Text(tr('retry'),
                            style: const TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                )
              : _buildContent(_order!),
    );
  }

  Widget _buildContent(FertilizerOrderDetail order) {
    final hasCreditDue = order.creditAmount > 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionCard(
            children: [
              Text(order.farmerName.isEmpty ? '-' : order.farmerName,
                  style:
                      const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('#${order.orderId}',
                  style: TextStyle(color: Colors.grey[600], fontSize: 12)),
              const SizedBox(height: 10),
              _detailRow(Icons.phone_outlined, tr('phone'), order.farmerPhone),
              _detailRow(Icons.location_on_outlined, tr('village'),
                  order.farmerVillage),
              _detailRow(Icons.calendar_today_outlined, tr('Date'),
                  order.createdAt),
              _detailRow(Icons.payment_outlined, tr('Payment_Mode'),
                  order.paymentMode),
            ],
          ),
          const SizedBox(height: 12),
          _sectionCard(
            children: [
              Text(tr('Products'),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              for (final line in order.products)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${line.productName} × ${line.quantity.toStringAsFixed(0)}',
                        ),
                      ),
                      Text(
                        '₹${line.lineAmount.toStringAsFixed(0)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              const Divider(height: 20),
              _amountRow(tr('Amount'), order.amount),
              if (order.discount > 0)
                _amountRow(tr('Discount'), -order.discount),
              _amountRow(tr('Amount_Paid'), order.amountPaid,
                  color: Colors.green),
              _amountRow(tr('Credit_Due'), order.creditAmount,
                  color: hasCreditDue ? Colors.red : Colors.green, bold: true),
            ],
          ),
          if (hasCreditDue) ...[
            const SizedBox(height: 12),
            _sectionCard(
              children: [
                Text(tr('Receive_Payment'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _paymentController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: tr('Amount'),
                    prefixIcon: const Icon(Icons.currency_rupee),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSubmittingPayment ? null : _submitPayment,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: kFpoBrandColor,
                        padding: const EdgeInsets.symmetric(vertical: 14)),
                    child: _isSubmittingPayment
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Text(tr('Record_Payment'),
                            style: const TextStyle(color: Colors.white)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionCard({required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: kFpoBrandColor),
          const SizedBox(width: 8),
          Text('$label: ', style: TextStyle(color: Colors.grey[700], fontSize: 13)),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _amountRow(String label, double value, {Color? color, bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          Text(
            '${value < 0 ? '-' : ''}₹${value.abs().toStringAsFixed(0)}',
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
