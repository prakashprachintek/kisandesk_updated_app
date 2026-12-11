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
const _kDue = Color(0xFFBE123C);
const _kPageSize = 10;

/// A farmer who owes the machine owner money, from
/// `machine_request_order/get_machine_credit_farmers`.
class CreditFarmer {
  final String farmerId;
  final String name;
  final String phone;
  final String village;
  final int ordersCount;
  final double totalCredit;

  const CreditFarmer({
    required this.farmerId,
    required this.name,
    required this.phone,
    required this.village,
    required this.ordersCount,
    required this.totalCredit,
  });

  factory CreditFarmer.fromJson(Map<String, dynamic> j) {
    String text(Object? v) => (v ?? '').toString().trim();
    return CreditFarmer(
      farmerId: text(j['farmer_id']),
      name: text(j['full_name']),
      phone: text(j['phone']),
      village: text(j['village']),
      ordersCount: parseAmount(j['orders_count']).round(),
      totalCredit: parseAmount(j['total_credit']),
    );
  }
}

/// Machine owner's Credit: total outstanding plus each farmer's pending
/// amount, searchable and loaded 10 at a time.
class MachineCreditPage extends StatefulWidget {
  const MachineCreditPage({super.key});

  @override
  State<MachineCreditPage> createState() => _MachineCreditPageState();
}

class _MachineCreditPageState extends State<MachineCreditPage> {
  final _scroll = ScrollController();
  final _searchController = TextEditingController();
  Timer? _debounce;
  final List<CreditFarmer> _farmers = [];
  String _search = '';
  int _page = 0;
  int _count = 0;
  double _totalCredit = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _requestId = 0;

  bool get _hasMore => _farmers.length < _count;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) _loadMore();
    });
    _refresh();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<({List<CreditFarmer> farmers, int count, double total, String? error})>
      _fetch(int page) async {
    try {
      final response = await http
          .post(
            Uri.parse(
                '${KD.api}/machine_request_order/get_machine_credit_farmers'),
            headers: KD.headers,
            body: jsonEncode({
              'userId': UserSession.userId ?? '',
              'search': _search,
              'currentPage': page,
              'pageSize': _kPageSize,
            }),
          )
          .timeout(const Duration(seconds: 20));
      Map<String, dynamic>? body;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {}
      if (response.statusCode == 200 && body?['status'] == 'success') {
        final farmers = ((body?['results'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => CreditFarmer.fromJson(e.cast<String, dynamic>()))
            .toList();
        return (
          farmers: farmers,
          count: parseAmount(body?['count']).round(),
          total: parseAmount(body?['totalCredit']),
          error: null,
        );
      }
      return (
        farmers: const <CreditFarmer>[],
        count: 0,
        total: 0.0,
        error: body?['message']?.toString() ?? tr('Something_went_wrong'),
      );
    } catch (_) {
      return (
        farmers: const <CreditFarmer>[],
        count: 0,
        total: 0.0,
        error: tr('Please_check_your_internet_connection'),
      );
    }
  }

  Future<void> _refresh() async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });
    final r = await _fetch(1);
    if (!mounted || id != _requestId) return;
    setState(() {
      _loading = false;
      if (r.error != null) {
        _error = r.error;
        return;
      }
      _farmers
        ..clear()
        ..addAll(r.farmers);
      _count = r.count;
      _totalCredit = r.total;
      _page = 1;
    });
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _error != null) return;
    final id = _requestId;
    setState(() => _loadingMore = true);
    final r = await _fetch(_page + 1);
    if (!mounted || id != _requestId) return;
    setState(() {
      _loadingMore = false;
      if (r.error != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(r.error!)));
        return;
      }
      _farmers.addAll(r.farmers);
      _count = r.count;
      _page += 1;
    });
  }

  void _onSearch(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final q = value.trim();
      if (!mounted || q == _search) return;
      _search = q;
      _refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: _kBrand,
        foregroundColor: Colors.white,
        title: Text(tr('Tile_Credit'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          _summary(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SizedBox(
              height: 44,
              child: TextField(
                controller: _searchController,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  hintText: tr('Search_credit_farmers_hint'),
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
                            _onSearch('');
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
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _summary() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [Color(0xFF1D6C5C), Color(0xFF2E8B74)]),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Total_credit_pending'),
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 4),
                Text(
                  _loading && _farmers.isEmpty
                      ? '…'
                      : formatRupees(_totalCredit),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(tr('Farmers'),
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 4),
              Text(_loading && _farmers.isEmpty ? '…' : '$_count',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return PartnerErrorView(message: _error!, onRetry: _refresh);
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: _farmers.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 100),
                Center(
                  child: Text(tr('No_credit_farmers'),
                      style: const TextStyle(color: _kTextMuted)),
                ),
              ],
            )
          : ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: _farmers.length + (_hasMore ? 1 : 0),
              itemBuilder: (context, i) {
                if (i >= _farmers.length) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final farmer = _farmers[i];
                return _FarmerCreditCard(
                  farmer,
                  onCollect: () async {
                    final paid = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              FarmerMachineCreditPage(farmer: farmer)),
                    );
                    if (paid == true && mounted) _refresh();
                  },
                );
              },
            ),
    );
  }
}

class _FarmerCreditCard extends StatelessWidget {
  final CreditFarmer farmer;
  final VoidCallback onCollect;
  const _FarmerCreditCard(this.farmer, {required this.onCollect});

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      if (farmer.village.isNotEmpty) farmer.village,
      if (farmer.phone.isNotEmpty) farmer.phone,
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        children: [
      Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: const Color(0xFFE8F5E9),
            child: Text(
              farmer.name.isEmpty ? '?' : farmer.name[0].toUpperCase(),
              style: const TextStyle(
                  color: _kBrand, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  farmer.name.isEmpty ? tr('Unknown') : farmer.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: _kTextDark),
                ),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle,
                        style: const TextStyle(
                            fontSize: 12.5, color: _kTextMuted)),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    tr('Credit_orders_count',
                        namedArgs: {'count': '${farmer.ordersCount}'}),
                    style:
                        const TextStyle(fontSize: 12.5, color: _kTextMuted),
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatRupees(farmer.totalCredit),
                style: const TextStyle(
                    color: _kDue, fontSize: 16, fontWeight: FontWeight.w800),
              ),
              Text(tr('Pending'),
                  style: const TextStyle(fontSize: 11, color: _kTextMuted)),
            ],
          ),
          if (farmer.phone.isNotEmpty)
            IconButton(
              tooltip: tr('Call'),
              onPressed: () =>
                  launchUrl(Uri(scheme: 'tel', path: farmer.phone)),
              icon: const Icon(Icons.call, color: _kBrand),
            ),
        ],
      ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onCollect,
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: Text(tr('Collect_payment'),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kBrand,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One unpaid order from `get_farmer_machine_credit_orders`.
class _CreditOrder {
  final String orderCode;
  final String machineName;
  final String workDate;
  final double serviceQuantity;
  final double finalAmount;
  final double amountReceived;
  final double pendingAmount;

  const _CreditOrder({
    required this.orderCode,
    required this.machineName,
    required this.workDate,
    required this.serviceQuantity,
    required this.finalAmount,
    required this.amountReceived,
    required this.pendingAmount,
  });

  factory _CreditOrder.fromJson(Map<String, dynamic> j) {
    String text(Object? v) => (v ?? '').toString().trim();
    return _CreditOrder(
      orderCode: text(j['order_code']),
      machineName: text(j['machine_name']),
      workDate: text(j['work_date']),
      serviceQuantity: parseAmount(j['service_quantity']),
      finalAmount: parseAmount(j['final_amount']),
      amountReceived: parseAmount(j['amount_received']),
      pendingAmount: parseAmount(j['pending_amount']),
    );
  }
}

/// A farmer's pending machine orders and a box to record a repayment
/// (`repay_farmer_machine_credit`, applied by the server across the
/// farmer's pending orders). Pops `true` after a payment so the credit
/// list reloads.
class FarmerMachineCreditPage extends StatefulWidget {
  final CreditFarmer farmer;
  const FarmerMachineCreditPage({super.key, required this.farmer});

  @override
  State<FarmerMachineCreditPage> createState() =>
      _FarmerMachineCreditPageState();
}

class _FarmerMachineCreditPageState extends State<FarmerMachineCreditPage> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  List<_CreditOrder> _orders = [];
  bool _loading = true;
  bool _saving = false;
  bool _paidSomething = false;
  String? _error;

  double get _totalPending =>
      _orders.fold(0.0, (sum, o) => sum + o.pendingAmount);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>?> _post(
      String path, Map<String, dynamic> body) async {
    final response = await http
        .post(Uri.parse('${KD.api}/machine_request_order/$path'),
            headers: KD.headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    String? error;
    List<_CreditOrder> orders = [];
    try {
      final body = await _post('get_farmer_machine_credit_orders', {
        'userId': UserSession.userId ?? '',
        'farmerId': widget.farmer.farmerId,
      });
      if (body?['status'] == 'success') {
        orders = ((body?['results'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => _CreditOrder.fromJson(e.cast<String, dynamic>()))
            .where((o) => o.pendingAmount > 0)
            .toList();
      } else {
        error = body?['message']?.toString() ?? tr('Something_went_wrong');
      }
    } catch (_) {
      error = tr('Please_check_your_internet_connection');
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
      _orders = orders;
    });
  }

  Future<void> _collect() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.parse(_amount.text.trim());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Collect_payment')),
        content: Text(tr('Collect_payment_confirm', namedArgs: {
          'amount': formatRupees(amount),
          'name': widget.farmer.name,
        })),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('Cancel'))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Confirm'),
                  style: const TextStyle(
                      color: _kBrand, fontWeight: FontWeight.bold))),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _saving = true);
    String? error;
    String? message;
    try {
      final body = await _post('repay_farmer_machine_credit', {
        'userId': UserSession.userId ?? '',
        'farmerId': widget.farmer.farmerId,
        'amount': amount == amount.roundToDouble() ? amount.round() : amount,
      });
      if (body?['status'] == 'success') {
        message = body?['message']?.toString();
      } else {
        error = body?['message']?.toString() ?? tr('Something_went_wrong');
      }
    } catch (_) {
      error = tr('Please_check_your_internet_connection');
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(error ??
          message ??
          tr('Payment_recorded', namedArgs: {'amount': formatRupees(amount)})),
      backgroundColor: error == null ? _kBrand : Colors.red,
    ));
    if (error != null) return;
    _paidSomething = true;
    _amount.clear();
    await _load();
    // Fully settled: nothing left here, go back to the refreshed list.
    if (mounted && _error == null && _orders.isEmpty) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.farmer;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _paidSomething);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F9),
        appBar: AppBar(
          backgroundColor: _kBrand,
          foregroundColor: Colors.white,
          title: Text(tr('Collect_payment'),
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? PartnerErrorView(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        _farmerHeader(f),
                        const SizedBox(height: 14),
                        Text(tr('Pending_orders'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _kTextDark)),
                        const SizedBox(height: 8),
                        if (_orders.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(tr('No_pending_orders'),
                                  style:
                                      const TextStyle(color: _kTextMuted)),
                            ),
                          )
                        else
                          ..._orders.map(_orderCard),
                        if (_orders.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          _paymentBox(),
                        ],
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _farmerHeader(CreditFarmer f) {
    final sub = [
      if (f.village.isNotEmpty) f.village,
      if (f.phone.isNotEmpty) f.phone,
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [Color(0xFF1D6C5C), Color(0xFF2E8B74)]),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.name.isEmpty ? tr('Unknown') : f.name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700)),
                if (sub.isNotEmpty)
                  Text(sub,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 12.5)),
                const SizedBox(height: 8),
                Text(tr('Total_credit_pending'),
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 12)),
                Text(formatRupees(_totalPending),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          if (f.phone.isNotEmpty)
            IconButton(
              tooltip: tr('Call'),
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: f.phone)),
              icon: const Icon(Icons.call, color: Colors.white),
            ),
        ],
      ),
    );
  }

  Widget _orderCard(_CreditOrder o) {
    Widget amount(String label, double v, {Color color = _kTextDark}) =>
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(fontSize: 11.5, color: _kTextMuted)),
              Text(formatRupees(v),
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: color,
                      fontSize: 13.5)),
            ],
          ),
        );
    final sub = [
      o.machineName,
      if (o.workDate.isNotEmpty) formatApiDate(o.workDate),
    ].where((e) => e.isNotEmpty).join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(o.orderCode.isEmpty ? '—' : '#${o.orderCode}',
              style: const TextStyle(
                  fontWeight: FontWeight.w700, color: _kTextDark)),
          if (sub.isNotEmpty)
            Text(sub,
                style: const TextStyle(fontSize: 12.5, color: _kTextMuted)),
          const SizedBox(height: 8),
          Row(
            children: [
              amount(tr('Final_amount'), o.finalAmount),
              amount(tr('Received'), o.amountReceived),
              amount(tr('Pending'), o.pendingAmount, color: _kDue),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paymentBox() {
    OutlineInputBorder line(Color c, [double w = 1.2]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c, width: w),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Collect_payment'),
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: _kTextDark)),
            const SizedBox(height: 10),
            TextFormField(
              controller: _amount,
              enabled: !_saving,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: tr('Amount_collected'),
                prefixText: '₹ ',
                helperText: tr('Max_amount',
                    namedArgs: {'amount': formatRupees(_totalPending)}),
                isDense: true,
                border: line(const Color(0xFF94A3B8)),
                enabledBorder: line(const Color(0xFF94A3B8)),
                focusedBorder: line(_kBrand, 2),
                errorBorder: line(Colors.red),
                focusedErrorBorder: line(Colors.red, 2),
                suffixIcon: TextButton(
                  onPressed: _saving
                      ? null
                      : () => _amount.text = _totalPending ==
                              _totalPending.roundToDouble()
                          ? _totalPending.round().toString()
                          : _totalPending.toString(),
                  child: Text(tr('Full')),
                ),
              ),
              validator: (v) {
                final a = double.tryParse((v ?? '').trim());
                if (a == null || a <= 0) return tr('Enter_valid_amount');
                if (a > _totalPending) {
                  return tr('Amount_exceeds_total',
                      namedArgs: {'total': formatRupees(_totalPending)});
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _saving ? null : _collect,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_circle_outline),
              label: Text(tr('Collect_payment'),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kBrand,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
