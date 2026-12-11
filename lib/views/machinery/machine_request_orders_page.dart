import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../partner/partner_common.dart';
import '../services/api_config.dart';
import '../services/user_session.dart';

const _kBrand = Color(0xFF1D6C5C);
const _kTextDark = Color(0xFF1E293B);
const _kTextMuted = Color(0xFF64748B);
const _kBorder = Color(0xFFE3E8EF);
const _kPageSize = 10;

/// Status values the API sends; '' asks the API for every status.
const _kStatusFilters = [
  '', 'Requested', 'Confirmed', 'In Progress', 'Completed',
  _kPaid, _kPending,
];

/// Payment filters: completed orders, split by `pending_amount`.
const _kPaid = 'Paid';
const _kPending = 'Pending';

/// One order from `machine_request_order/fetch_machine_request_orders`.
class _MachineOrder {
  final String id;
  final String orderCode;
  final String status;
  final String machineName;
  final String machineType;
  final String workType;
  final String workDate;
  final double quantity;
  final double rate;
  final String rateType;
  final double estimatedAmount;
  final String description;
  final String farmerName;
  final String farmerPhone;
  final String operatorName;
  final String createdAt;
  final int rejectedCount;
  final String paymentMode;
  final double serviceQuantity;
  final double finalAmount;
  final double amountReceived;
  final double pendingAmount;

  bool get isCompleted => status.trim().toLowerCase() == 'completed';

  /// Payment is known once the order is completed (the API fills these in).
  bool get isPaid => isCompleted && pendingAmount <= 0;

  const _MachineOrder({
    required this.id,
    required this.orderCode,
    required this.status,
    required this.machineName,
    required this.machineType,
    required this.workType,
    required this.workDate,
    required this.quantity,
    required this.rate,
    required this.rateType,
    required this.estimatedAmount,
    required this.description,
    required this.farmerName,
    required this.farmerPhone,
    required this.operatorName,
    required this.createdAt,
    required this.rejectedCount,
    required this.paymentMode,
    required this.serviceQuantity,
    required this.finalAmount,
    required this.amountReceived,
    required this.pendingAmount,
  });

  /// "2 acre" / "1.5 hour": the API sends a bare number, and its unit is
  /// in `rate_type` ("Per Acre", "Per Hour").
  String get quantityText {
    if (quantity <= 0) return '';
    final number = quantity == quantity.roundToDouble()
        ? quantity.round().toString()
        : quantity.toString();
    final unit = rateType.toLowerCase().replaceFirst('per', '').trim();
    return unit.isEmpty ? number : '$number $unit';
  }

  /// Matches the search box: order code, farmer, phone, machine, work.
  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return [
      orderCode, farmerName, farmerPhone, machineName, machineType,
      workType, operatorName, status,
    ].any((f) => f.toLowerCase().contains(q));
  }

  String get bookedOn {
    final parsed = DateTime.tryParse(createdAt);
    if (parsed == null) return createdAt;
    return DateFormat('dd-MM-yyyy, hh:mm a').format(parsed.toLocal());
  }

  factory _MachineOrder.fromJson(Map<String, dynamic> item) {
    String text(Object? v) => (v ?? '').toString().trim();
    final types = item['machine_type'];
    final rejectedBy = item['rejected_by'];
    return _MachineOrder(
      id: text(item['_id']),
      orderCode: text(item['order_code']),
      status: text(item['status']),
      machineName: text(item['machine_name']),
      machineType: types is List ? types.join(', ') : text(types),
      workType: text(item['work_type']),
      workDate: text(item['work_date']),
      quantity: parseAmount(item['work_in_quantity']),
      rate: parseAmount(item['rate_amount']),
      rateType: text(item['rate_type']),
      estimatedAmount: parseAmount(item['estimated_amount']),
      description: text(item['description']),
      farmerName: text(item['farmer_name']),
      farmerPhone: text(item['farmer_phone']),
      operatorName: text(item['operator_name']),
      createdAt: text(item['created_at']),
      rejectedCount: rejectedBy is List ? rejectedBy.length : 0,
      paymentMode: text(item['payment_mode']),
      serviceQuantity: parseAmount(item['service_quantity']),
      finalAmount: parseAmount(item['final_amount']),
      amountReceived: parseAmount(item['amount_received']),
      pendingAmount: parseAmount(item['pending_amount']),
    );
  }
}

/// Machine Orders for External Machine_owner accounts, both the owner
/// (`super_admin`) and their operators. The server decides which orders
/// each userId sees. Filtered by status on the server and loaded 10 at a
/// time as the list scrolls.
class MachineRequestOrdersPage extends StatefulWidget {
  const MachineRequestOrdersPage({super.key});

  @override
  State<MachineRequestOrdersPage> createState() =>
      _MachineRequestOrdersPageState();
}

class _MachineRequestOrdersPageState extends State<MachineRequestOrdersPage> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  final List<_MachineOrder> _allOrders = [];
  String _status = '';
  String _search = '';

  /// Search last sent to the server (the API may filter all orders, not
  /// just the pages loaded so far).
  String _serverSearch = '';

  /// Loaded orders that match the search box.
  List<_MachineOrder> get _orders => _allOrders
      .where((o) => o.matches(_search))
      .where((o) => switch (_status) {
            _kPaid => o.isPaid,
            _kPending => o.isCompleted && !o.isPaid,
            _ => true,
          })
      .toList();
  int _page = 0;
  int _total = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;

  /// Bumped on every refresh so a slow response for an old filter is
  /// dropped instead of mixing into the new list.
  int _requestId = 0;

  bool get _hasMore => _allOrders.length < _total;

  /// Stops the automatic next-page load from retrying in a loop after a
  /// failure; scrolling or pull-to-refresh tries again.
  bool _loadMoreFailed = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _refresh();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 300) {
      _loadMoreFailed = false;
      _loadMore();
    }
  }

  Future<void> _refresh() async {
    final id = ++_requestId;
    setState(() {
      _isLoading = true;
      // A next-page load still in flight is dropped below, so it won't
      // clear this itself.
      _isLoadingMore = false;
      _loadMoreFailed = false;
      _error = null;
    });
    final result = await _fetchPage(1);
    if (!mounted || id != _requestId) return;
    setState(() {
      _isLoading = false;
      if (result.error != null) {
        _error = result.error;
        return;
      }
      _allOrders
        ..clear()
        ..addAll(result.orders);
      _total = result.total;
      _page = 1;
    });
  }

  Future<void> _loadMore() async {
    if (_isLoading || _isLoadingMore || !_hasMore || _error != null) return;
    final id = _requestId;
    setState(() => _isLoadingMore = true);
    final result = await _fetchPage(_page + 1);
    if (!mounted || id != _requestId) return;
    setState(() {
      _isLoadingMore = false;
      if (result.error != null) {
        _loadMoreFailed = true;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result.error!)));
        return;
      }
      _allOrders.addAll(result.orders);
      _total = result.total;
      _page += 1;
    });
  }

  Future<({List<_MachineOrder> orders, int total, String? error})> _fetchPage(
      int page) async {
    try {
      final response = await http
          .post(
            Uri.parse(
                '${KD.api}/machine_request_order/fetch_machine_request_orders'),
            headers: KD.headers,
            body: jsonEncode({
              'userId': UserSession.userId ?? '',
              'currentPage': page,
              'pageSize': _kPageSize,
              // Paid / Pending are completed orders filtered here.
              'status':
                  (_status == _kPaid || _status == _kPending) ? 'Completed' : _status,
              if (_serverSearch.isNotEmpty) 'search': _serverSearch,
            }),
          )
          .timeout(const Duration(seconds: 20));
      Map<String, dynamic>? body;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {
        // Non-JSON body: handled as a failure below.
      }
      if (response.statusCode == 200 && body?['status'] == 'success') {
        final orders = ((body?['results'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => _MachineOrder.fromJson(e.cast<String, dynamic>()))
            .toList();
        final total = parseAmount(body?['total']).round();
        return (orders: orders, total: total, error: null);
      }
      return (
        orders: const <_MachineOrder>[],
        total: 0,
        error: body?['message']?.toString() ?? tr('Something_went_wrong'),
      );
    } catch (_) {
      return (
        orders: const <_MachineOrder>[],
        total: 0,
        error: tr('Please_check_your_internet_connection'),
      );
    }
  }

  /// Order ids with a status update in flight (button shows a spinner).
  final Set<String> _updating = {};

  /// `machine_request_order/update_request_status`: Confirmed → "In
  /// Progress" (Start), In Progress → "Completed" (Mark Completed).
  Future<bool> _updateStatus(_MachineOrder order, String newStatus) async {
    if (order.id.isEmpty || _updating.contains(order.id)) return false;
    // Completing collects the actual service given and the payment.
    _CompletionDetails? completion;
    if (newStatus == 'Completed') {
      completion = await showDialog<_CompletionDetails>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _CompleteOrderDialog(order),
      );
      if (completion == null || !mounted) return false;
    }

    setState(() => _updating.add(order.id));
    String? error;
    try {
      final response = await http
          .post(
            Uri.parse('${KD.api}/machine_request_order/update_request_status'),
            headers: KD.headers,
            body: jsonEncode({
              'userId': UserSession.userId ?? '',
              'requestId': order.id,
              'status': newStatus,
              if (completion != null) ...{
                'serviceQuantity': _jsonNum(completion.serviceQuantity),
                'paymentMode': completion.paymentMode,
                // Same as the web panel: only Credit sends amountReceived;
                // the server works out final/pending amounts itself.
                if (completion.paymentMode == 'Credit')
                  'amountReceived': _jsonNum(completion.amountReceived),
              },
            }),
          )
          .timeout(const Duration(seconds: 20));
      Map<String, dynamic>? body;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {}
      if (response.statusCode != 200 || body?['status'] != 'success') {
        error = body?['message']?.toString() ?? tr('Something_went_wrong');
      }
    } catch (_) {
      error = tr('Please_check_your_internet_connection');
    }
    if (!mounted) return false;
    setState(() => _updating.remove(order.id));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(error ??
          tr('Order_status_updated', namedArgs: {
            'order': order.orderCode,
            'status': tr(newStatus),
          })),
      backgroundColor: error == null ? _kBrand : Colors.red,
    ));
    if (error == null) _refresh();
    return error == null;
  }

  void _onSearchChanged(String value) {
    setState(() {}); // clear button + instant filter of loaded orders
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      final q = value.trim();
      if (!mounted || q == _serverSearch) return;
      _serverSearch = q;
      _refresh();
    });
    // Filter what's already loaded right away.
    _search = value.trim();
  }

  void _selectStatus(String status) {
    if (status == _status) return;
    _status = status;
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: _kBrand,
        foregroundColor: Colors.white,
        title: Text(
          tr('Tile_Machine_Orders'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SizedBox(
              height: 44,
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  hintText: tr('Search_machine_orders_hint'),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: EdgeInsets.zero,
                  prefixIcon: const Icon(Icons.search, color: _kTextMuted),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close,
                              size: 20, color: _kTextMuted),
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                        ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kBrand, width: 1.5),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              itemCount: _kStatusFilters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final status = _kStatusFilters[index];
                final selected = status == _status;
                return ChoiceChip(
                  label: Text(status.isEmpty ? tr('All') : tr(status)),
                  selected: selected,
                  onSelected: (_) => _selectStatus(status),
                  selectedColor: _kBrand,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: _kBorder),
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : _kTextDark,
                    fontWeight: FontWeight.w600,
                  ),
                );
              },
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return PartnerErrorView(message: _error!, onRetry: _refresh);
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: _orders.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 120),
                Center(
                  child: Text(tr('No_orders_found'),
                      style: const TextStyle(color: _kTextMuted)),
                ),
              ],
            )
          : ListView.builder(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              itemCount: _orders.length + (_hasMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= _orders.length) {
                  if (!_loadMoreFailed) {
                    WidgetsBinding.instance
                        .addPostFrameCallback((_) => _loadMore());
                  }
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final order = _orders[index];
                return _OrderCard(
                  order,
                  compact: true,
                  busy: _updating.contains(order.id),
                  onUpdateStatus: (s) => _updateStatus(order, s),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _MachineOrderDetailPage(
                        order: order,
                        onUpdateStatus: (s) => _updateStatus(order, s),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// 1.0 → 1, 1.5 → 1.5 (matches the web panel's request body).
num _jsonNum(double v) => v == v.roundToDouble() ? v.round() : v;

Color _statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'confirmed':
      return const Color(0xFF15803D);
    case 'completed':
      return const Color(0xFF2563EB);
    case 'in progress':
      return const Color(0xFF7C3AED);
    case 'rejected':
    case 'cancelled':
      return const Color(0xFFBE123C);
    default:
      return const Color(0xFFB45309);
  }
}

class _OrderCard extends StatelessWidget {
  final _MachineOrder order;
  final bool busy;
  final ValueChanged<String> onUpdateStatus;

  /// List tile: status, machine, work type, work date and customer only;
  /// tapping opens [_MachineOrderDetailPage] with everything.
  final bool compact;
  final VoidCallback? onTap;

  const _OrderCard(this.order,
      {required this.busy,
      required this.onUpdateStatus,
      this.compact = false,
      this.onTap});

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
      );

  static String _qtyWithUnit(double q, String rateType) {
    final n = q == q.roundToDouble() ? q.round().toString() : q.toString();
    final unit = rateType.toLowerCase().replaceFirst('per', '').trim();
    return unit.isEmpty ? n : '$n $unit';
  }

  /// Confirmed → Start (to "In Progress"); In Progress → Mark Completed.
  Widget? _actionButton() {
    final s = order.status.trim().toLowerCase();
    final String label;
    final String next;
    final IconData icon;
    if (s == 'confirmed') {
      label = tr('Start');
      next = 'In Progress';
      icon = Icons.play_arrow_rounded;
    } else if (s == 'in progress') {
      label = tr('Mark_Completed');
      next = 'Completed';
      icon = Icons.check_circle_outline;
    } else {
      return null;
    }
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: busy ? null : () => onUpdateStatus(next),
        icon: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : Icon(icon),
        label: Text(label,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        style: ElevatedButton.styleFrom(
          backgroundColor: _kBrand,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }

  Future<void> _call() async {
    await launchUrl(Uri(scheme: 'tel', path: order.farmerPhone));
  }

  @override
  Widget build(BuildContext context) {
    final status = order.status.isEmpty ? 'Requested' : order.status;
    final color = _statusColor(status);

    final card = Container(
      margin: compact ? null : const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.orderCode.isEmpty ? '—' : '#${order.orderCode}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _kTextDark,
                  ),
                ),
              ),
              if (order.isCompleted) ...[
                _pill(
                  order.isPaid
                      ? '${tr('Payment')}: ${tr('Paid')}'
                      : '${tr('Payment')}: ${tr('Pending')}',
                  order.isPaid
                      ? const Color(0xFF15803D)
                      : const Color(0xFFBE123C),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  tr(status),
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _InfoLine(
              Icons.agriculture_outlined, tr('Machine'), order.machineName),
          if (!compact)
            _InfoLine(Icons.category_outlined, tr('Machine_Type'),
                order.machineType),
          _InfoLine(Icons.build_outlined, tr('Work_Type'), order.workType),
          _InfoLine(Icons.event_outlined, tr('Work_Date'),
              formatApiDate(order.workDate)),
          if (!compact) ...[
          _InfoLine(Icons.straighten, tr('Quantity'), order.quantityText),
          _InfoLine(
            Icons.payments_outlined,
            tr('Rate'),
            order.rate > 0
                ? '${formatRupees(order.rate)} ${order.rateType}'.trim()
                : '',
          ),
          _InfoLine(Icons.notes_outlined, tr('Description'), order.description),
          _InfoLine(
            Icons.engineering_outlined,
            tr('Operator'),
            order.operatorName.isEmpty
                ? tr('Not_assigned')
                : order.operatorName,
          ),
          _InfoLine(Icons.schedule, tr('Booked_On'), order.bookedOn),
          // The API sends ids here, not names, so only the count is useful.
          _InfoLine(Icons.block, tr('Rejected_By'),
              order.rejectedCount > 0 ? '${order.rejectedCount}' : ''),
          ],
          // The customer is shown on Order Details only.
          if (!compact) ...[
          const Divider(height: 22, color: _kBorder),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              tr('Customer'),
              style: const TextStyle(
                  fontSize: 12,
                  color: _kTextMuted,
                  fontWeight: FontWeight.w600),
            ),
          ),
          Row(
            children: [
              const CircleAvatar(
                radius: 18,
                backgroundColor: Color(0xFFE8F5E9),
                child: Icon(Icons.person, color: _kBrand, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.farmerName.isEmpty
                          ? tr('Unknown')
                          : order.farmerName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _kTextDark,
                      ),
                    ),
                    if (order.farmerPhone.isNotEmpty)
                      Text(
                        order.farmerPhone,
                        style:
                            const TextStyle(fontSize: 12.5, color: _kTextMuted),
                      ),
                  ],
                ),
              ),
              if (order.estimatedAmount > 0)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatRupees(order.estimatedAmount),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _kBrand,
                      ),
                    ),
                    Text(
                      tr('Estimated_Amount'),
                      style: const TextStyle(fontSize: 11, color: _kTextMuted),
                    ),
                  ],
                ),
              if (order.farmerPhone.isNotEmpty)
                IconButton(
                  onPressed: _call,
                  icon: const Icon(Icons.call, color: _kBrand),
                ),
            ],
          ),
          ],
          if (!compact && order.isCompleted) ...[
            const Divider(height: 22, color: _kBorder),
            Text(
              tr('Service_and_payment'),
              style: const TextStyle(
                  fontSize: 12,
                  color: _kTextMuted,
                  fontWeight: FontWeight.w600),
            ),
            _InfoLine(Icons.task_alt, tr('Service_provided'),
                order.serviceQuantity > 0
                    ? _qtyWithUnit(order.serviceQuantity, order.rateType)
                    : '-'),
            _InfoLine(Icons.currency_rupee, tr('Final_amount'),
                formatRupees(order.finalAmount)),
            _InfoLine(Icons.account_balance_wallet_outlined,
                tr('Payment_mode'),
                order.paymentMode.isEmpty ? '-' : tr(order.paymentMode)),
            _InfoLine(Icons.payments_outlined, tr('Received'),
                formatRupees(order.amountReceived)),
            _InfoLine(Icons.hourglass_bottom, tr('Pending'),
                formatRupees(order.pendingAmount)),
          ],
          if (_actionButton() case final button?) ...[
            const SizedBox(height: 12),
            button,
          ],
          if (compact && onTap != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(tr('View_details'),
                      style: const TextStyle(
                          color: _kBrand,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600)),
                  const Icon(Icons.chevron_right, size: 18, color: _kBrand),
                ],
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return card;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: card,
        ),
      ),
    );
  }
}

/// Every detail of one machine order, with the same Start / Mark
/// Completed action as the list. Closes itself after a successful update
/// (the list has already reloaded).
class _MachineOrderDetailPage extends StatefulWidget {
  final _MachineOrder order;
  final Future<bool> Function(String status) onUpdateStatus;

  const _MachineOrderDetailPage(
      {required this.order, required this.onUpdateStatus});

  @override
  State<_MachineOrderDetailPage> createState() =>
      _MachineOrderDetailPageState();
}

class _MachineOrderDetailPageState extends State<_MachineOrderDetailPage> {
  bool _busy = false;

  Future<void> _update(String status) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await widget.onUpdateStatus(status);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: _kBrand,
        foregroundColor: Colors.white,
        title: Text(tr('Order_Details'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: _OrderCard(
          widget.order,
          busy: _busy,
          onUpdateStatus: _update,
        ),
      ),
    );
  }
}

/// "Label: value" row; takes no space when the order has no such value.
class _InfoLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoLine(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: _kTextMuted),
          const SizedBox(width: 6),
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: _kTextMuted),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _kTextDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What the operator entered in the Mark Completed form.
class _CompletionDetails {
  final double serviceQuantity;
  final double serviceAmount;
  final String paymentMode; // "Cash" | "Credit"
  final double amountReceived;
  const _CompletionDetails(this.serviceQuantity, this.serviceAmount,
      this.paymentMode, this.amountReceived);
}

/// Mark Completed form: actual service given (in the order's unit), the
/// resulting amount, and payment — Cash (paid in full) or Credit with the
/// amount received now (0 … total).
class _CompleteOrderDialog extends StatefulWidget {
  final _MachineOrder order;
  const _CompleteOrderDialog(this.order);

  @override
  State<_CompleteOrderDialog> createState() => _CompleteOrderDialogState();
}

class _CompleteOrderDialogState extends State<_CompleteOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qty;
  final _amount = TextEditingController();
  final _received = TextEditingController();

  /// Until the operator types their own amount, it follows service × rate.
  bool _amountEdited = false;
  String _mode = 'Cash';

  _MachineOrder get o => widget.order;

  /// "acres" / "hours" / "days" from rate_type ("Per Acre" …).
  String get _unit {
    final u = o.rateType.toLowerCase().replaceFirst('per', '').trim();
    if (u.isEmpty) return '';
    return u.endsWith('s') ? u : '${u}s';
  }

  String _num(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toString();

  double get _qtyValue => double.tryParse(_qty.text.trim()) ?? 0;

  /// Exact amount for the service: what the farmer owes.
  double get _total => double.tryParse(_amount.text.trim()) ?? 0;

  void _syncAmount() {
    if (_amountEdited) return;
    final a = _qtyValue * o.rate;
    _amount.text = a > 0 ? _num(a) : '';
  }
  double get _receivedValue =>
      _mode == 'Cash' ? _total : (double.tryParse(_received.text.trim()) ?? 0);

  @override
  void initState() {
    super.initState();
    _qty = TextEditingController(
        text: o.quantity > 0 ? _num(o.quantity) : '');
    _syncAmount();
  }

  @override
  void dispose() {
    _qty.dispose();
    _amount.dispose();
    _received.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _CompletionDetails(_qtyValue, _total, _mode, _receivedValue),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = (_total - _receivedValue).clamp(0, double.infinity);
    final subtitle = [
      o.orderCode,
      o.workType,
      if (o.rate > 0) '${tr('Rate')} ${formatRupees(o.rate)} ${o.rateType}',
    ].where((e) => e.trim().isNotEmpty).join(' · ');

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Mark_Completed'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(subtitle,
              style: const TextStyle(fontSize: 13, color: _kTextMuted)),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _qty,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(_syncAmount),
                decoration: _boxed(
                  labelText: tr('Actual_service_provided_unit',
                      namedArgs: {'unit': _unit.isEmpty ? '' : '($_unit)'}),
                  helperText: o.quantity > 0
                      ? tr('Farmer_requested_qty', namedArgs: {
                          'qty': '${_num(o.quantity)} $_unit'.trim()
                        })
                      : null,
                ),
                validator: (v) {
                  final q = double.tryParse((v ?? '').trim());
                  return q == null || q <= 0
                      ? tr('Enter_service_provided')
                      : null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() => _amountEdited = true),
                decoration: _boxed(
                  labelText: tr('Exact_amount_for_service'),
                  prefixText: '₹ ',
                  helperText: o.rate > 0
                      ? tr('Amount_at_rate', namedArgs: {
                          'amount': formatRupees(_qtyValue * o.rate)
                        })
                      : null,
                ),
                validator: (v) {
                  final a = double.tryParse((v ?? '').trim());
                  return a == null || a <= 0 ? tr('Enter_service_amount') : null;
                },
              ),
              const SizedBox(height: 14),
              Text(tr('Payment'),
                  style: const TextStyle(
                      color: _kTextMuted, fontWeight: FontWeight.w600)),
              Row(
                children: [
                  Expanded(
                    child: RadioListTile<String>(
                      value: 'Cash',
                      groupValue: _mode,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(tr('Cash_paid_in_full')),
                      onChanged: (v) => setState(() => _mode = v!),
                    ),
                  ),
                  Expanded(
                    child: RadioListTile<String>(
                      value: 'Credit',
                      groupValue: _mode,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(tr('Credit')),
                      onChanged: (v) => setState(() => _mode = v!),
                    ),
                  ),
                ],
              ),
              if (_mode == 'Credit') ...[
                const SizedBox(height: 6),
                TextFormField(
                  controller: _received,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: _boxed(
                    labelText: tr('Amount_received_now'),
                    prefixText: '₹ ',
                  ),
                  validator: (v) {
                    final a = double.tryParse((v ?? '').trim());
                    if (a == null || a < 0) {
                      return tr('Enter_amount_received');
                    }
                    if (a > _total) {
                      return tr('Amount_exceeds_total',
                          namedArgs: {'total': formatRupees(_total)});
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F6F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    _sumRow(tr('Total_amount'), formatRupees(_total),
                        bold: true),
                    _sumRow(tr('Received'), formatRupees(_receivedValue)),
                    if (_mode == 'Credit')
                      _sumRow(tr('Pending'), formatRupees(pending.toDouble()),
                          color: Colors.red, bold: true),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
          child: Text(tr('Cancel')),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: _kBrand,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 42),
          ),
          child: Text(tr('Complete'),
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  /// Always-visible outline (the app theme only outlines some states).
  InputDecoration _boxed(
      {required String labelText, String? helperText, String? prefixText}) {
    OutlineInputBorder line(Color c, [double w = 1.2]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: labelText,
      helperText: helperText,
      prefixText: prefixText,
      isDense: true,
      border: line(const Color(0xFF94A3B8)),
      enabledBorder: line(const Color(0xFF94A3B8)),
      focusedBorder: line(_kBrand, 2),
      errorBorder: line(Colors.red),
      focusedErrorBorder: line(Colors.red, 2),
    );
  }

  Widget _sumRow(String label, String value,
      {bool bold = false, Color? color}) {
    final style = TextStyle(
      color: color ?? _kTextDark,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}
