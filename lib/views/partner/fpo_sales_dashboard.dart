import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'add_sales_entry_page.dart';
import 'fpo_agro_partner_home_page.dart';
import 'invoice_preview_dialog.dart';
import 'sales_entry_model.dart';

const int _kPageSize = 10;

/// Daily sales log for the FPO/Agro Partner — offline point-of-sale
/// entries, fetched from the same `fetch_fertilizer_orders` endpoint the
/// web admin's "Manage Orders" screen uses, scoped to `bookMode: "Offline"`.
/// Mobile view intentionally shows only Farmer / Amount / Action — the
/// full breakdown (products, phone, village, date) is available via the
/// row's view action — mirroring the simplified column set requested for
/// the mobile app vs. the fuller web admin table.
class FpoSalesDashboard extends StatefulWidget {
  const FpoSalesDashboard({super.key});

  @override
  State<FpoSalesDashboard> createState() => _FpoSalesDashboardState();
}

class _FpoSalesDashboardState extends State<FpoSalesDashboard> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<SalesEntry> _entries = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  String _searchQuery = '';
  int _currentPage = 1;
  int _totalCount = 0;

  @override
  void initState() {
    super.initState();
    _fetchSales(reset: true);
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
    if (_entries.length >= _totalCount) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _fetchSales();
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      setState(() => _searchQuery = value.trim());
      _fetchSales(reset: true);
    });
  }

  Future<void> _fetchSales({bool reset = false}) async {
    if (reset) {
      setState(() {
        _isLoading = true;
        _error = null;
        _currentPage = 1;
      });
    } else {
      setState(() => _isLoadingMore = true);
    }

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
        Uri.parse("${KD.api}/fertilizer/fetch_fertilizer_orders"),
        headers: KD.headers,
        body: jsonEncode({
          "storeId": storeId,
          "userId": UserSession.partnerAdminUserId ?? "",
          "userType": UserSession.partnerUserType ?? "",
          "search": _searchQuery,
          "currentPage": reset ? 1 : _currentPage,
          "pageSize": _kPageSize,
          "status": "",
          "fromDate": "",
          "toDate": "",
          "bookMode": "Offline",
        }),
      );

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data["status"] == "success") {
        final results = (data["results"] as List<dynamic>? ?? [])
            .map((e) => SalesEntry.fromJson(e as Map<String, dynamic>))
            .toList();
        setState(() {
          _entries = reset ? results : [..._entries, ...results];
          _totalCount = (data["count"] as num?)?.toInt() ?? _entries.length;
          _currentPage = (reset ? 1 : _currentPage) + 1;
          _isLoading = false;
          _isLoadingMore = false;
        });
      } else {
        setState(() {
          _error = data["message"]?.toString() ?? tr('Failed_to_load_sales');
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

  void _showDetails(SalesEntry entry) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              entry.farmerName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text('#${entry.orderId}',
                style: TextStyle(color: Colors.grey[600], fontSize: 12)),
            const SizedBox(height: 12),
            _detailRow(Icons.phone_outlined, tr('phone'), entry.farmerPhone),
            _detailRow(
                Icons.location_on_outlined, tr('village'), entry.farmerVillage),
            _detailRow(
                Icons.calendar_today_outlined, tr('Date'), entry.date),
            const SizedBox(height: 12),
            Text(tr('Products'),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            for (final line in entry.products)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${line.product} × ${line.quantity.toStringAsFixed(0)}',
                      ),
                    ),
                    Text(
                      '₹${line.sellPrice.toStringAsFixed(0)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            const Divider(height: 20),
            _detailRow(Icons.currency_rupee, tr('Total_Amount'),
                '₹${entry.amount.toStringAsFixed(0)}'),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: kFpoBrandColor),
          const SizedBox(width: 10),
          Text('$label: ', style: TextStyle(color: Colors.grey[700])),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(
          tr('Sales_Dashboard'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: kFpoBrandColor,
        tooltip: tr('Add_Sales_Entry'),
        shape: const CircleBorder(),
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddSalesEntryPage()),
          );
          _fetchSales(reset: true);
        },
        child: const Icon(Icons.add, size: 28),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: tr('Search_by_farmer_name'),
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
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _buildError()
                    : _entries.isEmpty
                        ? Center(
                            child: Text(
                              tr('No_Sales_found'),
                              style: TextStyle(color: Colors.grey[600]),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => _fetchSales(reset: true),
                            child: ListView(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 4),
                              children: [
                                _buildHeaderRow(),
                                ..._entries.map((e) => _buildDataRow(e)),
                                if (_isLoadingMore)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 16),
                                    child: Center(
                                        child: CircularProgressIndicator()),
                                  ),
                                const SizedBox(height: 80),
                              ],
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
            onPressed: () => _fetchSales(reset: true),
            style: ElevatedButton.styleFrom(backgroundColor: kFpoBrandColor),
            child: Text(tr('retry'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kFpoBrandColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(tr('Farmer'),
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(
            flex: 2,
            child: Text(tr('Amount'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(
            flex: 2,
            child: Text(tr('Action'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildDataRow(SalesEntry entry) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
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
          Expanded(
            flex: 3,
            child: Text(
              entry.farmerName.isEmpty ? '-' : entry.farmerName,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '₹${entry.amount.toStringAsFixed(0)}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            flex: 2,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: Icon(Icons.remove_red_eye_outlined, color: kFpoBrandColor),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _showDetails(entry),
                ),
                IconButton(
                  icon: Icon(Icons.receipt_long_outlined, color: kFpoBrandColor),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  tooltip: tr('Invoice'),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => InvoicePreviewDialog(entry: entry),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
