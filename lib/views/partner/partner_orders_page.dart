import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'fpo_agro_partner_home_page.dart';
import 'partner_common.dart';

const int _kPageSize = 10;

/// Tab name as reported in `tabCounts`, mapped to its translation key, in
/// display order. Retailer preorders from `dealer_preorder/fetch_orders`:
const Map<String, String> _kPreorderTabs = {
  'All': 'All',
  'Pending': 'Pending',
  'Confirmed': 'Confirmed',
  'Out for Delivery': 'Out_for_Delivery',
  'Completed': 'Completed',
  'Rejected': 'Rejected',
  'Pending Payment': 'Pending_Payment',
};

/// Dealer incoming orders from `dealer_preorder/fetch_incoming_orders`. Its
/// "Pending Payment" tab filters on `dealerPaymentStatus`, not `status`.
const Map<String, String> _kIncomingTabs = {
  'All': 'All',
  'Pending': 'Pending',
  'Confirmed': 'Confirmed',
  'Out for Delivery': 'Out_for_Delivery',
  'Delivered': 'Delivered',
  'Completed': 'Completed',
  'Rejected': 'Rejected',
  'Pending Payment': 'Pending_Payment',
};

/// Status values from the API mapped to translation keys, for `status` and
/// `payment_status`. An unknown value is shown as the API sent it.
const Map<String, String> _kStatusLabels = {
  'Pending': 'Pending',
  'Confirmed': 'Confirmed',
  'Out for Delivery': 'Out_for_Delivery',
  'Delivered': 'Delivered',
  'Completed': 'Completed',
  'Rejected': 'Rejected',
  'Received': 'Received',
  'Cancelled': 'Cancelled',
};

String _statusLabel(String status) {
  final key = _kStatusLabels[status];
  return key == null ? status : tr(key);
}

Color _statusColor(String status) {
  switch (status) {
    case 'Completed':
    case 'Delivered':
    case 'Received':
      return Colors.green.shade700;
    case 'Rejected':
    case 'Cancelled':
      return Colors.red.shade700;
    case 'Pending':
      return Colors.orange.shade800;
    default:
      return Colors.blue.shade700;
  }
}

/// One product line of an order.
class PreorderProduct {
  final String name;
  final bool removed;
  final double quantity;
  final double price;
  final double amount;

  const PreorderProduct({
    required this.name,
    required this.removed,
    required this.quantity,
    required this.price,
    required this.amount,
  });

  factory PreorderProduct.fromJson(Map<String, dynamic> json) {
    return PreorderProduct(
      name: (json['product_name'] ?? '').toString(),
      removed: json['removed'] == true,
      quantity: parseAmount(json['quantity']),
      price: parseAmount(json['price']),
      amount: parseAmount(json['amount']),
    );
  }
}

/// One order from `dealer_preorder/fetch_orders` or `fetch_incoming_orders`.
/// [partyName] is the other side of the order: the dealer for a Retailer, the
/// buyer for a Dealer. The commission fields only come with incoming orders.
class Preorder {
  final String orderId;
  final String status;
  final String paymentStatus;
  final String partyName;
  final double commissionPercentage;
  final double commissionAmount;
  final double? payableAmount;
  final String deliveryPersonName;
  final String deliveryPersonPhone;
  final String createdAt;
  final double totalAmount;
  final List<PreorderProduct> products;

  const Preorder({
    required this.orderId,
    required this.status,
    required this.paymentStatus,
    required this.partyName,
    required this.commissionPercentage,
    required this.commissionAmount,
    required this.payableAmount,
    required this.deliveryPersonName,
    required this.deliveryPersonPhone,
    required this.createdAt,
    required this.totalAmount,
    required this.products,
  });

  factory Preorder.fromJson(Map<String, dynamic> json) {
    return Preorder(
      orderId: (json['order_id'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      paymentStatus:
          (json['payment_status'] ?? json['dealer_payment_status'] ?? '')
              .toString(),
      partyName: (json['dealer_name'] ?? json['buyer_name'] ?? '').toString(),
      commissionPercentage: parseAmount(json['commission_percentage']),
      commissionAmount: parseAmount(json['commission_amount']),
      payableAmount: json['dealer_payable_amount'] == null
          ? null
          : parseAmount(json['dealer_payable_amount']),
      deliveryPersonName: (json['delivery_person_name'] ?? '').toString(),
      deliveryPersonPhone: (json['delivery_person_phone'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      totalAmount: parseAmount(json['total_amount']),
      products: (json['products'] as List<dynamic>? ?? [])
          .map((p) => PreorderProduct.fromJson(p as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Orders with status tabs, search and load-more paging. Tapping an order
/// opens [PreorderDetailPage]. Shows a Retailer's preorders by default, or a
/// Dealer's incoming orders when [incoming] is true.
class PartnerOrdersPage extends StatefulWidget {
  final bool incoming;

  const PartnerOrdersPage({super.key, this.incoming = false});

  @override
  State<PartnerOrdersPage> createState() => _PartnerOrdersPageState();
}

class _PartnerOrdersPageState extends State<PartnerOrdersPage> {
  // keepScrollOffset off: a new tab or search rebuilds the list, which should
  // start at the top rather than restore the previous list's position.
  final _scrollController = ScrollController(keepScrollOffset: false);
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<Preorder> _orders = [];
  Map<String, int> _tabCounts = {};
  String _selectedTab = 'All';
  String _searchQuery = '';
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  int _nextPage = 1;
  int _total = 0;

  /// Bumped on every reset. A response from an older request is ignored, so
  /// quickly switching tabs can't show one tab's rows under another.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _fetch(reset: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_isLoading || _isLoadingMore || _orders.length >= _total) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _fetch();
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      _searchQuery = value.trim();
      _fetch(reset: true);
    });
  }

  void _selectTab(String tab) {
    if (tab == _selectedTab) return;
    setState(() => _selectedTab = tab);
    _fetch(reset: true);
  }

  Future<void> _fetch({bool reset = false}) async {
    if (reset) _requestId++;
    final requestId = _requestId;

    setState(() {
      if (reset) {
        _isLoading = true;
        _error = null;
      } else {
        _isLoadingMore = true;
      }
    });

    // Incoming orders are scoped by user alone; preorders need the store.
    final userId = UserSession.partnerAdminUserId ?? "";
    final storeId = UserSession.partnerStoreId ?? "";
    if (widget.incoming ? userId.isEmpty : storeId.isEmpty) {
      setState(() {
        _error = tr('Store_info_missing_switch_again');
        _isLoading = false;
        _isLoadingMore = false;
      });
      return;
    }

    final page = reset ? 1 : _nextPage;
    final tabStatus = _selectedTab == 'All' ? "" : _selectedTab;
    try {
      final response = await http.post(
        Uri.parse(widget.incoming
            ? "${KD.api}/dealer_preorder/fetch_incoming_orders"
            : "${KD.api}/dealer_preorder/fetch_orders"),
        headers: KD.headers,
        body: jsonEncode(widget.incoming
            ? {
                "userId": userId,
                "search": _searchQuery,
                "currentPage": page,
                "pageSize": _kPageSize,
                "status": _selectedTab == 'Pending Payment' ? "" : tabStatus,
                "dealerPaymentStatus":
                    _selectedTab == 'Pending Payment' ? "Pending" : "",
                "fromDate": "",
                "toDate": "",
              }
            : {
                "storeId": storeId,
                "userId": userId,
                "userType": UserSession.partnerUserType ?? "",
                "search": _searchQuery,
                "currentPage": page,
                "pageSize": _kPageSize,
                "status": tabStatus,
                "fromDate": "",
                "toDate": "",
              }),
      );
      final body = jsonDecode(response.body);
      if (!mounted || requestId != _requestId) return;

      if (response.statusCode == 200 && body["status"] == "success") {
        final rows = (body["results"] as List<dynamic>? ?? [])
            .map((e) => Preorder.fromJson(e as Map<String, dynamic>))
            .toList();
        final counts = (body["tabCounts"] as Map?)?.map(
          (key, value) => MapEntry('$key', parseAmount(value).round()),
        );
        // A fast response can arrive before the loading spinner has replaced
        // the old list, so that list's position has to be reset explicitly.
        if (reset && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
        setState(() {
          _orders = reset ? rows : [..._orders, ...rows];
          _total = (body["total"] as num?)?.toInt() ?? _orders.length;
          _tabCounts = counts ?? _tabCounts;
          _nextPage = page + 1;
          _isLoading = false;
          _isLoadingMore = false;
        });
      } else {
        setState(() {
          _error =
              body["message"]?.toString() ?? tr('Failed_to_load_preorders');
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = tr('Please_check_your_internet_connection');
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(
          tr(widget.incoming ? 'Incoming_Orders' : 'Preorder'),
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
                hintText: tr('Search_orders'),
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
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: (widget.incoming ? _kIncomingTabs : _kPreorderTabs)
                  .entries
                  .map((tab) {
                final count = _tabCounts[tab.key];
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      count == null ? tr(tab.value) : '${tr(tab.value)} ($count)',
                    ),
                    selected: _selectedTab == tab.key,
                    onSelected: (_) => _selectTab(tab.key),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return PartnerErrorView(
        message: _error!,
        onRetry: () => _fetch(reset: true),
      );
    }
    if (_orders.isEmpty) {
      return Center(
        child: Text(
          tr(widget.incoming ? 'No_orders_found' : 'No_preorders_found'),
          style: TextStyle(color: Colors.grey[600]),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _fetch(reset: true),
      child: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        children: [
          ..._orders.map(_buildOrderCard),
          if (_isLoadingMore)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(Preorder order) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PreorderDetailPage(
              order: order,
              partyLabel: tr(widget.incoming ? 'Buyer' : 'Dealer'),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '#${order.orderId}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  _StatusBadge(status: order.status),
                ],
              ),
              const SizedBox(height: 6),
              if (order.partyName.isNotEmpty)
                Text(
                  order.partyName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatApiDate(order.createdAt),
                      style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                    ),
                  ),
                  Text(
                    formatRupees(order.totalAmount),
                    style: const TextStyle(fontWeight: FontWeight.bold),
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

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _statusLabel(status),
        style:
            TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Full details of one preorder, already loaded by the list.
class PreorderDetailPage extends StatelessWidget {
  final Preorder order;
  final String partyLabel;

  const PreorderDetailPage({
    super.key,
    required this.order,
    required this.partyLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(
          tr('Order_Details'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _card([
            _row(tr('Order_ID'), order.orderId),
            _row(tr('Date'), formatApiDate(order.createdAt)),
            _row(partyLabel, order.partyName),
            _badgeRow(tr('Status'), order.status),
            _badgeRow(tr('Payment_Status'), order.paymentStatus),
            if (order.deliveryPersonName.isNotEmpty)
              _row(tr('Delivery_Person'), order.deliveryPersonName),
            if (order.deliveryPersonPhone.isNotEmpty)
              _row(tr('phone'), order.deliveryPersonPhone),
          ]),
          const SizedBox(height: 12),
          _card([
            Text(
              tr('Products'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            for (final product in order.products)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.removed
                                ? '${product.name} (${tr('Removed')})'
                                : product.name,
                            style: product.removed
                                ? const TextStyle(
                                    decoration: TextDecoration.lineThrough)
                                : null,
                          ),
                          Text(
                            '${product.quantity.toStringAsFixed(0)} × '
                            '${formatRupees(product.price)}',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatRupees(product.amount),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Total_Amount'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  formatRupees(order.totalAmount),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            if (order.payableAmount != null) ...[
              const SizedBox(height: 8),
              _row(
                '${tr('Commission')} '
                '(${order.commissionPercentage.toStringAsFixed(0)}%)',
                formatRupees(order.commissionAmount),
              ),
              _row(tr('Payable_Amount'), formatRupees(order.payableAmount!)),
            ],
          ]),
        ],
      ),
    );
  }

  Widget _card(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: TextStyle(color: Colors.grey[700])),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value.isEmpty ? '-' : value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badgeRow(String label, String status) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: TextStyle(color: Colors.grey[700])),
          ),
          Expanded(
            flex: 3,
            child: Align(
              alignment: Alignment.centerLeft,
              child: status.isEmpty
                  ? const Text('-')
                  : _StatusBadge(status: status),
            ),
          ),
        ],
      ),
    );
  }
}
