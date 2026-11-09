import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'fpo_agro_partner_home_page.dart';
import 'partner_common.dart';

/// One row of the statement from `ledger/get_ledger_statement`.
class LedgerEntry {
  final String date;
  final String particulars;
  final String voucherType;
  final String voucherNo;
  final String counterpartyName;
  final double commissionAmount;
  final double debit;
  final double credit;
  final double balance;

  const LedgerEntry({
    required this.date,
    required this.particulars,
    required this.voucherType,
    required this.voucherNo,
    required this.counterpartyName,
    required this.commissionAmount,
    required this.debit,
    required this.credit,
    required this.balance,
  });

  factory LedgerEntry.fromJson(Map<String, dynamic> json) {
    return LedgerEntry(
      date: (json['date'] ?? '').toString(),
      particulars: (json['particulars'] ?? '').toString(),
      voucherType: (json['voucherType'] ?? '').toString(),
      voucherNo: (json['voucherNo'] ?? '').toString(),
      counterpartyName: (json['counterpartyName'] ?? '').toString(),
      commissionAmount: parseAmount(json['commissionAmount']),
      debit: parseAmount(json['debit']),
      credit: parseAmount(json['credit']),
      balance: parseAmount(json['balance']),
    );
  }
}

/// Ledger statement for a chosen date range, defaulting to the last 3 months.
/// The endpoint has no paging: it returns the whole range.
///
/// [direction] is what the web admin sends for this kind of account:
/// "purchase" for a Retailer's statement, "sale" for a Dealer's.
class PartnerLedgerPage extends StatefulWidget {
  final String direction;

  const PartnerLedgerPage({super.key, required this.direction});

  @override
  State<PartnerLedgerPage> createState() =>
      _PartnerLedgerPageState();
}

class _PartnerLedgerPageState extends State<PartnerLedgerPage> {
  static final _apiDate = DateFormat('yyyy-MM-dd');
  static final _displayDate = DateFormat('dd-MM-yyyy');

  late DateTime _from;
  late DateTime _to;

  List<LedgerEntry> _entries = [];
  double _openingBalance = 0;
  double _closingBalance = 0;
  double _totalDebit = 0;
  double _totalCredit = 0;
  bool _isLoading = true;
  String? _error;

  /// A response from an older request is ignored, so changing the date range
  /// twice quickly can't leave the earlier range on screen.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _to = DateTime(now.year, now.month, now.day);
    _from = DateTime(now.year, now.month - 3, now.day);
    _fetch();
  }

  Future<void> _fetch() async {
    final requestId = ++_requestId;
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
        Uri.parse("${KD.api}/ledger/get_ledger_statement"),
        headers: KD.headers,
        body: jsonEncode({
          "storeId": storeId,
          "userId": UserSession.partnerAdminUserId ?? "",
          "userType": UserSession.partnerUserType ?? "",
          "direction": widget.direction,
          "fromDate": _apiDate.format(_from),
          "toDate": _apiDate.format(_to),
        }),
      );
      final body = jsonDecode(response.body);
      if (!mounted || requestId != _requestId) return;

      if (response.statusCode == 200 && body["status"] == "success") {
        setState(() {
          _entries = (body["entries"] as List<dynamic>? ?? [])
              .map((e) => LedgerEntry.fromJson(e as Map<String, dynamic>))
              .toList();
          _openingBalance = parseAmount(body["openingBalance"]);
          _closingBalance = parseAmount(body["closingBalance"]);
          _totalDebit = parseAmount(body["totalDebit"]);
          _totalCredit = parseAmount(body["totalCredit"]);
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = body["message"]?.toString() ?? tr('Failed_to_load_ledger');
          _isLoading = false;
        });
      }
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = tr('Please_check_your_internet_connection');
        _isLoading = false;
      });
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: DateTimeRange(start: _from, end: _to),
    );
    if (picked == null || !mounted) return;
    _from = picked.start;
    _to = picked.end;
    _fetch();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(
          tr('Order_Ledger'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _pickDateRange,
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: kFpoBrandColor,
                ),
                icon: const Icon(Icons.date_range),
                label: Text(
                  '${_displayDate.format(_from)}  -  ${_displayDate.format(_to)}',
                ),
              ),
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
      return PartnerErrorView(message: _error!, onRetry: _fetch);
    }
    return RefreshIndicator(
      onRefresh: _fetch,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          _buildSummary(),
          const SizedBox(height: 8),
          if (_entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  tr('No_ledger_entries_found'),
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ),
            )
          else
            ..._entries.map(_buildEntry),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          _summaryRow(tr('Opening_Balance'), _openingBalance),
          _summaryRow(tr('Total_Debit'), _totalDebit),
          _summaryRow(tr('Total_Credit'), _totalCredit),
          const Divider(height: 16),
          _summaryRow(tr('Closing_Balance'), _closingBalance, bold: true),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, double amount, {bool bold = false}) {
    final weight = bold ? FontWeight.bold : FontWeight.w500;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontWeight: weight))),
          Text(formatRupees(amount), style: TextStyle(fontWeight: weight)),
        ],
      ),
    );
  }

  Widget _buildEntry(LedgerEntry entry) {
    final isDebit = entry.debit != 0;
    final voucher = [entry.voucherType, entry.voucherNo]
        .where((part) => part.isNotEmpty)
        .join(' • ');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.particulars,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                formatApiDate(entry.date),
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
          if (voucher.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                voucher,
                style: TextStyle(fontSize: 12, color: Colors.grey[700]),
              ),
            ),
          if (entry.counterpartyName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                entry.counterpartyName,
                style: TextStyle(fontSize: 12, color: Colors.grey[700]),
              ),
            ),
          if (entry.commissionAmount != 0)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${tr('Commission')}: ${formatRupees(entry.commissionAmount)}',
                style: TextStyle(fontSize: 12, color: Colors.grey[700]),
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${isDebit ? tr('Debit') : tr('Credit')}: '
                  '${formatRupees(isDebit ? entry.debit : entry.credit)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isDebit ? Colors.red[700] : Colors.green[800],
                  ),
                ),
              ),
              Text(
                '${tr('Balance')}: ${formatRupees(entry.balance)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
