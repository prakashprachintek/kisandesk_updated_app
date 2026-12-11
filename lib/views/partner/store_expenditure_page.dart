import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'partner_common.dart';

const _kBrand = Color(0xFF1D6C5C);
const _kTextDark = Color(0xFF1E293B);
const _kTextMuted = Color(0xFF64748B);
const _kBorder = Color(0xFFE3E8EF);
const _kIn = Color(0xFF15803D);
const _kOut = Color(0xFFBE123C);
const _kPageSize = 10;

/// Entry types the API sends; '' asks for all of them.
const _kTypes = ['', 'Sale', 'Purchase', 'Credit Repayment', 'Expenditure'];

/// Store cash flow ("My Expenditure" on the web) from
/// `fertilizer/get_cash_flow_entries`: money in/out for a date range,
/// filterable by entry type, loaded 10 at a time.
class StoreExpenditurePage extends StatefulWidget {
  const StoreExpenditurePage({super.key});

  @override
  State<StoreExpenditurePage> createState() => _StoreExpenditurePageState();
}

class _StoreExpenditurePageState extends State<StoreExpenditurePage> {
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _entries = [];
  late DateTimeRange _range;
  String _type = '';
  int _page = 0;
  int _count = 0;
  double _totalIn = 0, _totalOut = 0, _net = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _requestId = 0;

  bool get _hasMore => _entries.length < _count;
  static final _apiDate = DateFormat('yyyy-MM-dd');

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _range = DateTimeRange(
        start: DateTime(now.year, now.month, 1),
        end: DateTime(now.year, now.month, now.day));
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) _loadMore();
    });
    _refresh();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _fetch(int page) async {
    final response = await http
        .post(
          Uri.parse('${KD.api}/fertilizer/get_cash_flow_entries'),
          headers: KD.headers,
          body: jsonEncode({
            'storeId': UserSession.partnerStoreId ?? '',
            'userId': UserSession.userId ?? '',
            'userType': UserSession.partnerUserType ?? '',
            'type': _type,
            'fromDate': _apiDate.format(_range.start),
            'toDate': _apiDate.format(_range.end),
            'currentPage': page,
            'pageSize': _kPageSize,
          }),
        )
        .timeout(const Duration(seconds: 20));
    final body = jsonDecode(response.body);
    if (response.statusCode == 200 &&
        body is Map<String, dynamic> &&
        body['status'] == 'success') {
      return body;
    }
    throw Exception(
        (body is Map ? body['message']?.toString() : null) ?? '');
  }

  List<Map<String, dynamic>> _rows(Map<String, dynamic> body) =>
      ((body['results'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();

  Future<void> _refresh() async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
    });
    try {
      final body = await _fetch(1);
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _entries
          ..clear()
          ..addAll(_rows(body));
        _count = parseAmount(body['count']).round();
        _totalIn = parseAmount(body['totalIn']);
        _totalOut = parseAmount(body['totalOut']);
        _net = parseAmount(body['netCashFlow']);
        _page = 1;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _loading = false;
        _error = msg.isNotEmpty
            ? msg
            : tr('Please_check_your_internet_connection');
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _error != null) return;
    final id = _requestId;
    setState(() => _loadingMore = true);
    try {
      final body = await _fetch(_page + 1);
      if (!mounted || id != _requestId) return;
      setState(() {
        _loadingMore = false;
        _entries.addAll(_rows(body));
        _page += 1;
      });
    } catch (_) {
      if (!mounted || id != _requestId) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr('Please_check_your_internet_connection'))));
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _range,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
            colorScheme:
                Theme.of(context).colorScheme.copyWith(primary: _kBrand)),
        child: child!,
      ),
    );
    if (picked == null) return;
    _range = picked;
    _refresh();
  }

  String _typeLabel(String t) => t.isEmpty ? tr('All') : tr(t);

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd MMM yyyy');
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: _kBrand,
        foregroundColor: Colors.white,
        title: Text(tr('Tile_Expenditure'),
            style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: InkWell(
              onTap: _pickRange,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.date_range, color: _kBrand, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${fmt.format(_range.start)}  –  ${fmt.format(_range.end)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, color: _kTextDark),
                      ),
                    ),
                    const Icon(Icons.expand_more, color: _kTextMuted),
                  ],
                ),
              ),
            ),
          ),
          _summary(),
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              itemCount: _kTypes.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final t = _kTypes[i];
                final selected = t == _type;
                return ChoiceChip(
                  label: Text(_typeLabel(t)),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: _kBrand,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: _kBorder),
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : _kTextDark,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) {
                    if (t == _type) return;
                    _type = t;
                    _refresh();
                  },
                );
              },
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _summary() {
    Widget box(String label, double v, Color color, IconData icon) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 15, color: color),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              color: color,
                              fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(_loading ? '…' : formatRupees(v),
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: color)),
                ),
              ],
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          box(tr('Money_in'), _totalIn, _kIn, Icons.south_west),
          const SizedBox(width: 8),
          box(tr('Money_out'), _totalOut, _kOut, Icons.north_east),
          const SizedBox(width: 8),
          box(tr('Net'), _net, _net < 0 ? _kOut : _kBrand,
              Icons.account_balance_wallet_outlined),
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
      child: _entries.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                Center(
                  child: Text(tr('No_entries_found'),
                      style: const TextStyle(color: _kTextMuted)),
                ),
              ],
            )
          : ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: _entries.length + (_hasMore ? 1 : 0),
              itemBuilder: (context, i) {
                if (i >= _entries.length) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return _entryCard(_entries[i]);
              },
            ),
    );
  }

  Widget _entryCard(Map<String, dynamic> e) {
    String text(Object? v) => (v ?? '').toString().trim();
    final isIn = text(e['direction']).toLowerCase() == 'in';
    final color = isIn ? _kIn : _kOut;
    final type = text(e['type']);
    final category = text(e['category']);
    final orderId = text(e['order_id']);
    final farmer = text(e['farmer_name']);
    final when = DateTime.tryParse(text(e['created_at']));
    final sub = [
      if (orderId.isNotEmpty && orderId != 'SELF') '#$orderId',
      if (farmer.isNotEmpty) farmer,
      if (when != null) DateFormat('dd MMM, hh:mm a').format(when.toLocal()),
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(isIn ? Icons.south_west : Icons.north_east,
                color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [tr(type), if (category.isNotEmpty) tr(category)]
                      .join(' · '),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: _kTextDark),
                ),
                if (text(e['message']).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(text(e['message']),
                        style: const TextStyle(
                            fontSize: 12.5, color: _kTextDark)),
                  ),
                if (sub.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(sub,
                        style: const TextStyle(
                            fontSize: 12, color: _kTextMuted)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${isIn ? '+' : '−'} ${formatRupees(parseAmount(e['amount']))}',
            style: TextStyle(
                color: color, fontWeight: FontWeight.w800, fontSize: 14.5),
          ),
        ],
      ),
    );
  }
}
