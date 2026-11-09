import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'fpo_agro_partner_home_page.dart';
import 'fpo_credit_dashboard.dart';
import 'order_detail_page.dart';

/// One credit order line for a farmer, as returned by
/// `fertilizer/get_farmer_credit_orders`.
class CreditOrder {
  final String id;
  final String orderId;
  final String createdAt;
  final double amount;
  final double amountPaid;
  final double creditAmount;
  final String status;

  const CreditOrder({
    required this.id,
    required this.orderId,
    required this.createdAt,
    required this.amount,
    required this.amountPaid,
    required this.creditAmount,
    required this.status,
  });

  factory CreditOrder.fromJson(Map<String, dynamic> json) {
    return CreditOrder(
      id: (json['_id'] ?? '').toString(),
      orderId: (json['order_id'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      amount: double.tryParse('${json['amount'] ?? 0}') ?? 0,
      amountPaid: double.tryParse('${json['amountPaid'] ?? 0}') ?? 0,
      creditAmount: double.tryParse('${json['creditAmount'] ?? 0}') ?? 0,
      status: (json['status'] ?? '').toString(),
    );
  }

  static String formatDate(String rawDate) {
    final parsed = DateTime.tryParse(rawDate);
    if (parsed == null) return rawDate;
    return DateFormat('dd-MM-yyyy').format(parsed);
  }
}

/// Bottom sheet showing the individual credit orders behind one farmer's
/// total-credit figure on [FpoCreditDashboard] — fetched fresh from
/// `fertilizer/get_farmer_credit_orders` each time it's opened.
class CreditFarmerOrdersSheet extends StatefulWidget {
  final CreditFarmer farmer;

  const CreditFarmerOrdersSheet({super.key, required this.farmer});

  @override
  State<CreditFarmerOrdersSheet> createState() =>
      _CreditFarmerOrdersSheetState();
}

class _CreditFarmerOrdersSheetState extends State<CreditFarmerOrdersSheet> {
  List<CreditOrder> _orders = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchOrders();
  }

  Future<void> _fetchOrders() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/fertilizer/get_farmer_credit_orders"),
        headers: KD.headers,
        body: jsonEncode({
          "storeId": UserSession.partnerStoreId ?? "",
          "userId": UserSession.partnerAdminUserId ?? "",
          "userType": UserSession.partnerUserType ?? "",
          "farmerId": widget.farmer.farmerId,
        }),
      );

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data["status"] == "success") {
        final orders = (data["results"] as List<dynamic>? ?? [])
            .map((e) => CreditOrder.fromJson(e as Map<String, dynamic>))
            .toList();
        setState(() {
          _orders = orders;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error =
              data["message"]?.toString() ?? tr('Failed_to_load_credit_farmers');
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

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return Colors.green;
      case 'cancelled':
      case 'rejected':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.farmer.fullName.isEmpty ? '-' : widget.farmer.fullName,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  if (widget.farmer.phone.isNotEmpty) ...[
                    Icon(Icons.phone_outlined, size: 14, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(widget.farmer.phone,
                        style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                    const SizedBox(width: 12),
                  ],
                  if (widget.farmer.village.isNotEmpty) ...[
                    Icon(Icons.location_on_outlined,
                        size: 14, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(widget.farmer.village,
                        style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: kFpoBrandColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('Total_Credit'),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(
                      '₹${widget.farmer.totalCredit.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: kFpoBrandColor,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_error!,
                                    style: TextStyle(color: Colors.grey[700])),
                                const SizedBox(height: 12),
                                ElevatedButton(
                                  onPressed: _fetchOrders,
                                  style: ElevatedButton.styleFrom(
                                      backgroundColor: kFpoBrandColor),
                                  child: Text(tr('retry'),
                                      style:
                                          const TextStyle(color: Colors.white)),
                                ),
                              ],
                            ),
                          )
                        : _orders.isEmpty
                            ? Center(
                                child: Text(tr('No_Credit_Farmers_found'),
                                    style: TextStyle(color: Colors.grey[600])),
                              )
                            : ListView.builder(
                                controller: scrollController,
                                itemCount: _orders.length,
                                itemBuilder: (_, i) => _buildOrderCard(_orders[i]),
                              ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOrderCard(CreditOrder order) {
    final statusColor = _statusColor(order.status);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OrderDetailPage(orderId: order.id),
        ),
      ),
      child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('#${order.orderId}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  order.status.isEmpty ? '-' : order.status,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            CreditOrder.formatDate(order.createdAt),
            style: TextStyle(color: Colors.grey[500], fontSize: 11),
          ),
          const Divider(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _amountColumn(tr('Amount'), order.amount, Colors.black87),
              _amountColumn(tr('Paid'), order.amountPaid, Colors.green),
              _amountColumn(tr('Credit'), order.creditAmount, kFpoBrandColor),
            ],
          ),
        ],
      ),
      ),
    );
  }

  Widget _amountColumn(String label, double value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[600])),
        const SizedBox(height: 2),
        Text(
          '₹${value.toStringAsFixed(0)}',
          style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 13),
        ),
      ],
    );
  }
}
