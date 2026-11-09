import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'fpo_agro_partner_home_page.dart';

const int _kPageSize = 10;

/// One stocked product in the retailer's inventory, as returned by
/// `retailer_inventory/fetch_inventory`. Stock and expiry figures are
/// computed server-side — `available_quantity` is used as-is rather than
/// re-deriving it from total/sold.
class InventoryItem {
  final String id;
  final String name;
  final String category;
  final double packSize;
  final String unit;
  final double? salePrice;
  final double availableQuantity;
  final double expiredQuantity;
  final double expiringSoonQuantity;
  final String nearestExpiryDate;
  final String imageUrl;

  const InventoryItem({
    required this.id,
    required this.name,
    required this.category,
    required this.packSize,
    required this.unit,
    required this.salePrice,
    required this.availableQuantity,
    required this.expiredQuantity,
    required this.expiringSoonQuantity,
    required this.nearestExpiryDate,
    required this.imageUrl,
  });

  factory InventoryItem.fromJson(Map<String, dynamic> json) {
    final images = json['images'] as List<dynamic>?;
    final firstImage = images != null && images.isNotEmpty
        ? images.first as Map<String, dynamic>?
        : null;
    return InventoryItem(
      id: (json['_id'] ?? '').toString(),
      name: (json['product_name'] ?? '').toString(),
      category: (json['product_category'] ?? '').toString(),
      packSize: double.tryParse('${json['product_quantity'] ?? 0}') ?? 0,
      unit: (json['product_unit'] ?? '').toString(),
      salePrice: json['sale_price'] == null
          ? null
          : double.tryParse('${json['sale_price']}'),
      availableQuantity:
          double.tryParse('${json['available_quantity'] ?? 0}') ?? 0,
      expiredQuantity:
          double.tryParse('${json['expired_quantity'] ?? 0}') ?? 0,
      expiringSoonQuantity:
          double.tryParse('${json['expiring_soon_quantity'] ?? 0}') ?? 0,
      nearestExpiryDate: (json['nearest_expiry_date'] ?? '').toString(),
      imageUrl: (firstImage?['url'] ?? '').toString(),
    );
  }
}

/// Lists the FPO/Agro Partner's stocked inventory — fetched from the same
/// `retailer_inventory/fetch_inventory` endpoint the web admin's inventory
/// screen uses, scoped to the partner's store, with server-side search.
class FpoInventoryDashboard extends StatefulWidget {
  const FpoInventoryDashboard({super.key});

  @override
  State<FpoInventoryDashboard> createState() => _FpoInventoryDashboardState();
}

class _FpoInventoryDashboardState extends State<FpoInventoryDashboard> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<InventoryItem> _items = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  String _searchQuery = '';
  int _currentPage = 1;
  int _totalCount = 0;
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _fetchInventory(reset: true);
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
      _fetchInventory();
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      setState(() => _searchQuery = value.trim());
      _fetchInventory(reset: true);
    });
  }

  Future<void> _fetchInventory({bool reset = false}) async {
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
        Uri.parse("${KD.api}/retailer_inventory/fetch_inventory"),
        headers: KD.headers,
        body: jsonEncode({
          "storeId": storeId,
          "userId": UserSession.partnerAdminUserId ?? "",
          "userType": UserSession.partnerUserType ?? "",
          "search": _searchQuery,
          "currentPage": reset ? 1 : _currentPage,
          "pageSize": _kPageSize,
          "status": "",
          "availabilityRange": "",
        }),
      );

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data["status"] == "success") {
        final rows = (data["results"] as List<dynamic>? ?? [])
            .map((e) => InventoryItem.fromJson(e as Map<String, dynamic>))
            .toList();
        final count = (data["total"] as num?)?.toInt() ?? rows.length;

        setState(() {
          _items = reset ? rows : [..._items, ...rows];
          _totalCount = count;
          _currentPage = (reset ? 1 : _currentPage) + 1;
          _isLoading = false;
          _isLoadingMore = false;
        });
      } else {
        setState(() {
          _error =
              data["message"]?.toString() ?? tr('Failed_to_load_inventory');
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
    final categories = <String>{
      'All',
      ..._items
          .map((e) => e.category.trim())
          .where((c) => c.isNotEmpty)
          .map((c) => c[0].toUpperCase() + c.substring(1)),
    }.toList();
    final visibleItems = _selectedCategory == 'All'
        ? _items
        : _items
            .where((e) =>
                e.category.trim().toLowerCase() ==
                _selectedCategory.toLowerCase())
            .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(
          tr('Inventory_Dashboard'),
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
                hintText: tr('Search_by_item_name'),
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
          if (categories.length > 1)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final cat = categories[index];
                  final selected = cat == _selectedCategory;
                  return ChoiceChip(
                    label: Text(cat),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedCategory = cat),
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
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _buildError()
                    : visibleItems.isEmpty
                        ? Center(
                            child: Text(
                              tr('No_Inventory_found'),
                              style: TextStyle(color: Colors.grey[600]),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => _fetchInventory(reset: true),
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
                                return _buildItemCard(visibleItems[index]);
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
            onPressed: () => _fetchInventory(reset: true),
            style: ElevatedButton.styleFrom(backgroundColor: kFpoBrandColor),
            child: Text(tr('retry'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  static String _formatDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    return parsed == null ? raw : DateFormat('dd-MM-yyyy').format(parsed);
  }

  Widget _stockTag(String label, Color color) {
    return Container(
      margin: const EdgeInsets.only(top: 6, right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildItemImage(InventoryItem item) {
    const fallback = Icon(Icons.inventory_2_outlined, color: kFpoBrandColor);
    if (item.imageUrl.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: kFpoBrandColor.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: fallback,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        item.imageUrl,
        width: 44,
        height: 44,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const SizedBox(width: 44, height: 44, child: fallback),
      ),
    );
  }

  Widget _buildItemCard(InventoryItem item) {
    final available = item.availableQuantity;
    final lowStock = available <= 0;
    return Container(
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
          _buildItemImage(item),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name.isEmpty ? '-' : item.name,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                if (item.packSize > 0)
                  Text(
                    '${tr('Pack_size')}: ${item.packSize.toStringAsFixed(0)} ${item.unit}',
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                if (item.category.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item.category,
                      style: TextStyle(color: Colors.grey[500], fontSize: 11),
                    ),
                  ),
                if (item.nearestExpiryDate.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '${tr('Expiry_date')}: ${_formatDate(item.nearestExpiryDate)}',
                      style: TextStyle(color: Colors.grey[600], fontSize: 12),
                    ),
                  ),
                if (item.expiredQuantity > 0 || item.expiringSoonQuantity > 0)
                  Wrap(
                    children: [
                      if (item.expiredQuantity > 0)
                        _stockTag(
                            '${tr('Expired')}: ${item.expiredQuantity.toStringAsFixed(0)}',
                            Colors.red),
                      if (item.expiringSoonQuantity > 0)
                        _stockTag(
                            '${tr('Expiring_soon')}: ${item.expiringSoonQuantity.toStringAsFixed(0)}',
                            Colors.orange.shade800),
                    ],
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: lowStock
                      ? Colors.red.withOpacity(0.1)
                      : kFpoBrandColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${tr('Available')}: ${available.toStringAsFixed(0)}',
                  style: TextStyle(
                    color: lowStock ? Colors.red : kFpoBrandColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              if (item.salePrice != null) ...[
                const SizedBox(height: 6),
                Text(
                  '₹${item.salePrice!.toStringAsFixed(0)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
