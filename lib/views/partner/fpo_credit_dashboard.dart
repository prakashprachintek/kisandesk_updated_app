import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'credit_farmer_orders_sheet.dart';
import 'fpo_agro_partner_home_page.dart';

const int _kPageSize = 10;

/// A farmer with an outstanding credit balance, as returned by
/// `fertilizer/get_credit_farmers`.
class CreditFarmer {
  final String farmerId;
  final String fullName;
  final String phone;
  final String village;
  final double totalCredit;
  final int ordersCount;

  const CreditFarmer({
    required this.farmerId,
    required this.fullName,
    required this.phone,
    required this.village,
    required this.totalCredit,
    required this.ordersCount,
  });

  factory CreditFarmer.fromJson(Map<String, dynamic> json) {
    return CreditFarmer(
      farmerId: (json['farmer_id'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      village: (json['village'] ?? '').toString(),
      totalCredit: double.tryParse('${json['total_credit'] ?? 0}') ?? 0,
      ordersCount: int.tryParse('${json['orders_count'] ?? 0}') ?? 0,
    );
  }
}

/// Lists farmers who currently have an outstanding credit balance with
/// this store — fetched from `fertilizer/get_credit_farmers`, with
/// server-side search (by name/phone) and a client-side village filter
/// (the API has no village filter of its own — confirmed by testing it
/// directly, a village-only search returns zero results even though
/// matching farmers exist).
class FpoCreditDashboard extends StatefulWidget {
  const FpoCreditDashboard({super.key});

  @override
  State<FpoCreditDashboard> createState() => _FpoCreditDashboardState();
}

class _FpoCreditDashboardState extends State<FpoCreditDashboard> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<CreditFarmer> _items = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  String _searchQuery = '';
  int _currentPage = 1;
  int _totalCount = 0;
  double _totalCredit = 0;
  String _selectedVillage = 'All';

  @override
  void initState() {
    super.initState();
    _fetchCreditFarmers(reset: true);
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_isLoadingMore || _isLoading) return;
    if (_items.length >= _totalCount) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _fetchCreditFarmers();
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      setState(() => _searchQuery = value.trim());
      _fetchCreditFarmers(reset: true);
    });
  }

  Future<void> _fetchCreditFarmers({bool reset = false}) async {
    if (reset) {
      setState(() {
        _isLoading = true;
        _error = null;
        _currentPage = 1;
      });
    } else {
      setState(() => _isLoadingMore = true);
    }

    // Without storeId the API returns credit farmers across every store,
    // not just this partner's.
    final storeId = UserSession.partnerStoreId;
    if (storeId == null || storeId.isEmpty) {
      setState(() {
        _error = tr('Store_info_missing_switch_again');
        _isLoading = false;
        _isLoadingMore = false;
      });
      return;
    }

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/fertilizer/get_credit_farmers"),
        headers: KD.headers,
        body: jsonEncode({
          "storeId": storeId,
          "userId": UserSession.partnerAdminUserId ?? "",
          "userType": UserSession.partnerUserType ?? "",
          "search": _searchQuery,
          "currentPage": reset ? 1 : _currentPage,
          "pageSize": _kPageSize,
        }),
      );

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data["status"] == "success") {
        final rows = (data["results"] as List<dynamic>? ?? [])
            .map((e) => CreditFarmer.fromJson(e as Map<String, dynamic>))
            .toList();
        final count = (data["count"] as num?)?.toInt() ?? rows.length;
        final totalCredit =
            double.tryParse('${data["totalCredit"] ?? 0}') ?? 0;

        setState(() {
          _items = reset ? rows : [..._items, ...rows];
          _totalCount = count;
          _totalCredit = totalCredit;
          _currentPage = (reset ? 1 : _currentPage) + 1;
          _isLoading = false;
          _isLoadingMore = false;
        });
      } else {
        setState(() {
          _error = data["message"]?.toString() ??
              tr('Failed_to_load_credit_farmers');
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = tr('Please_check_your_internet_connection');
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final villages = <String>{
      'All',
      ..._items
          .map((e) => e.village.trim())
          .where((v) => v.isNotEmpty)
          .map((v) => v[0].toUpperCase() + v.substring(1)),
    }.toList();
    final visibleItems = _selectedVillage == 'All'
        ? _items
        : _items
            .where((e) =>
                e.village.trim().toLowerCase() ==
                _selectedVillage.toLowerCase())
            .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(
          tr('Credit_Dashboard'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: tr('Search_by_farmer_name_or_phone'),
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
          if (villages.length > 1)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                itemCount: villages.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final village = villages[index];
                  final selected = village == _selectedVillage;
                  return ChoiceChip(
                    label: Text(village),
                    selected: selected,
                    onSelected: (_) =>
                        setState(() => _selectedVillage = village),
                    selectedColor: kFpoBrandColor,
                    backgroundColor: Colors.white,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                  );
                },
              ),
            ),
          if (!_isLoading && _error == null)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: kFpoBrandColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${tr('Total_Credit')} ($_totalCount)',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '₹${_totalCredit.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: kFpoBrandColor,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _buildError()
                    : visibleItems.isEmpty
                        ? Center(
                            child: Text(
                              tr('No_Credit_Farmers_found'),
                              style: TextStyle(color: Colors.grey[600]),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => _fetchCreditFarmers(reset: true),
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              itemCount: visibleItems.length +
                                  (_isLoadingMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index >= visibleItems.length) {
                                  return const Padding(
                                    padding:
                                        EdgeInsets.symmetric(vertical: 16),
                                    child: Center(
                                        child: CircularProgressIndicator()),
                                  );
                                }
                                return _buildFarmerCard(visibleItems[index]);
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error!, style: TextStyle(color: Colors.grey[700])),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => _fetchCreditFarmers(reset: true),
            style: ElevatedButton.styleFrom(backgroundColor: kFpoBrandColor),
            child:
                Text(tr('retry'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildFarmerCard(CreditFarmer farmer) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => CreditFarmerOrdersSheet(farmer: farmer),
      ),
      child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: kFpoBrandColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_outline, color: kFpoBrandColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  farmer.fullName.isEmpty ? '-' : farmer.fullName,
                  style:
                      const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                if (farmer.phone.isNotEmpty)
                  Text(
                    farmer.phone,
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                if (farmer.village.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      farmer.village,
                      style: TextStyle(color: Colors.grey[500], fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${farmer.totalCredit.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: kFpoBrandColor,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${farmer.ordersCount} ${tr('Orders')}',
                style: TextStyle(color: Colors.grey[500], fontSize: 11),
              ),
            ],
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right, color: Colors.grey[400]),
        ],
      ),
      ),
    );
  }
}
