import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'fpo_agro_partner_home_page.dart';
import 'partner_common.dart';

/// Dealer/Retailer summary screen from `admin/get_dashboard_data`: store
/// balance, order counts by status, and farmer/labour/machine totals. Dealer
/// responses also carry order and commission amounts, shown when present.
class PartnerMainDashboardPage extends StatefulWidget {
  const PartnerMainDashboardPage({super.key});

  @override
  State<PartnerMainDashboardPage> createState() =>
      _PartnerMainDashboardPageState();
}

class _PartnerMainDashboardPageState extends State<PartnerMainDashboardPage> {
  Map<String, dynamic>? _data;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final storeId = UserSession.partnerStoreId;
    if (storeId == null || storeId.isEmpty) {
      setState(() {
        _error = tr('Store_info_missing_switch_again');
        _isLoading = false;
      });
      return;
    }

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/admin/get_dashboard_data"),
        headers: KD.headers,
        body: jsonEncode({
          "userId": UserSession.partnerAdminUserId ?? "",
          "storeId": storeId,
          "userType": UserSession.partnerUserType ?? "",
          "storeList": [storeId],
        }),
      );
      final body = jsonDecode(response.body);
      if (!mounted) return;
      if (response.statusCode == 200 && body["status"] == "success") {
        setState(() {
          _data = (body["results"] as Map?)?.cast<String, dynamic>() ?? {};
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = body["message"]?.toString() ?? tr('Failed_to_load_dashboard');
          _isLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = tr('Please_check_your_internet_connection');
        _isLoading = false;
      });
    }
  }

  int _count(String key) => parseAmount(_data?[key]).round();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(
          tr('Main_Dashboard'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? PartnerErrorView(message: _error!, onRetry: _fetch)
              : RefreshIndicator(onRefresh: _fetch, child: _buildContent()),
    );
  }

  Widget _buildContent() {
    final balance = parseAmount(_data?['store_balance']);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Store_Balance'),
                style: TextStyle(color: Colors.grey[700]),
              ),
              const SizedBox(height: 4),
              Text(
                formatRupees(balance),
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: balance < 0 ? Colors.red[700] : Colors.green[800],
                ),
              ),
            ],
          ),
        ),
        _sectionTitle(tr('Orders')),
        _statGrid([
          _Stat(tr('Received'), _count('receivedOrdersCount'),
              Icons.inbox_outlined),
          _Stat(tr('Pending'), _count('pendingOrdersCount'),
              Icons.hourglass_empty),
          _Stat(tr('Confirmed'), _count('confirmedOrdersCount'),
              Icons.check_circle_outline),
          _Stat(tr('Out_for_Delivery'), _count('outForDeliveryOrdersCount'),
              Icons.local_shipping_outlined),
          _Stat(tr('Delivered'), _count('deliveredOrdersCount'),
              Icons.inventory_2_outlined),
          _Stat(tr('Completed'), _count('completedOrdersCount'),
              Icons.task_alt),
          _Stat(tr('Rejected'), _count('rejectedOrdersCount'),
              Icons.cancel_outlined),
        ]),
        if (_data?.containsKey('totalOrderAmount') ?? false) ...[
          _sectionTitle(tr('Order_Amounts')),
          _amountCard([
            MapEntry(tr('Total_Order_Amount'), 'totalOrderAmount'),
            MapEntry(tr('Paid_Amount'), 'paidOrderAmount'),
            MapEntry(tr('Pending_Amount'), 'pendingOrderAmount'),
            MapEntry(tr('Total_Commission'), 'totalCommissionAmount'),
            MapEntry(tr('Paid_Commission'), 'paidCommissionAmount'),
            MapEntry(tr('Pending_Commission'), 'pendingCommissionAmount'),
          ]),
        ],
        _sectionTitle(tr('Overview')),
        _statGrid([
          _Stat(tr('Farmers'), _count('farmerCount'), Icons.people_outline),
          _Stat(tr('Labours'), _count('labourCount'), Icons.engineering_outlined),
          _Stat(tr('Machines'), _count('machineCount'),
              Icons.agriculture_outlined),
        ]),
      ],
    );
  }

  /// Label to response key, shown as rupee amounts.
  Widget _amountCard(List<MapEntry<String, String>> rows) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: rows
            .map(
              (row) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.key,
                        style: TextStyle(color: Colors.grey[700]),
                      ),
                    ),
                    Text(
                      formatRupees(parseAmount(_data?[row.value])),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _statGrid(List<_Stat> stats) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 2.1,
      children: stats.map(_buildStatCard).toList(),
    );
  }

  Widget _buildStatCard(_Stat stat) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(stat.icon, color: kFpoBrandColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${stat.value}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text(
                  stat.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat {
  final String label;
  final int value;
  final IconData icon;

  const _Stat(this.label, this.value, this.icon);
}
