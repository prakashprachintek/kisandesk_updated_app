import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'package:flutter/services.dart';

import '../../src/shared/presentation/widgets/app_message_dialog.dart';
import '../partner/partner_common.dart';
import '../services/api_config.dart';
import '../services/user_session.dart';

const _kBrand = Color(0xFF1D6C5C);
const _kTextDark = Color(0xFF1E293B);
const _kTextMuted = Color(0xFF64748B);
const _kBorder = Color(0xFFE3E8EF);

class _Operator {
  final String name;
  final String phone;
  final String status;
  final String createdAt;

  const _Operator({
    required this.name,
    required this.phone,
    required this.status,
    required this.createdAt,
  });

  factory _Operator.fromJson(Map<String, dynamic> json) {
    final name = [json['first_name'], json['last_name']]
        .map((v) => (v ?? '').toString().trim())
        .where((v) => v.isNotEmpty)
        .join(' ');
    return _Operator(
      name: name,
      phone: (json['phone_number'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }

  bool get isActive => status.trim().toLowerCase() == 'active';
}

/// The machine owner's operators, from
/// `machine_owner/get_machine_owner_operators`. The response's `max` is the
/// most operators this owner can have, shown as "1 of 5".
class MachineOwnerOperatorsPage extends StatefulWidget {
  const MachineOwnerOperatorsPage({super.key});

  @override
  State<MachineOwnerOperatorsPage> createState() =>
      _MachineOwnerOperatorsPageState();
}

class _MachineOwnerOperatorsPageState
    extends State<MachineOwnerOperatorsPage> {
  List<_Operator> _operators = [];
  int? _max;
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

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/machine_owner/get_machine_owner_operators"),
        headers: KD.headers,
        body: jsonEncode({"userId": UserSession.userId ?? ""}),
      );
      Map<String, dynamic>? body;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {
        // Non-JSON body: handled as a failure below.
      }
      if (!mounted) return;
      if (response.statusCode == 200 && body?["status"] == "success") {
        final results = (body?["results"] as List?) ?? const [];
        setState(() {
          _operators = results
              .whereType<Map>()
              .map((e) => _Operator.fromJson(e.cast<String, dynamic>()))
              .toList();
          final max = body?["max"];
          _max = max == null ? null : parseAmount(max).round();
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = body?["message"]?.toString() ?? tr('Something_went_wrong');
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: _kBrand,
        foregroundColor: Colors.white,
        title: Text(
          tr('Tile_Operators'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? PartnerErrorView(message: _error!, onRetry: _fetch)
              : RefreshIndicator(onRefresh: _fetch, child: _buildList()),
      floatingActionButton: _isLoading || _error != null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: _kBrand,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1),
              label: Text(tr('Add_Operator')),
              onPressed: _openAddOperator,
            ),
    );
  }

  bool get _atLimit => _max != null && _operators.length >= _max!;

  Future<void> _openAddOperator() async {
    if (_atLimit) {
      await showAppMessageDialog(
        context,
        message: tr('Operator_limit_reached', namedArgs: {'max': '$_max'}),
        isError: true,
      );
      return;
    }
    final added = await showDialog<bool>(
      context: context,
      builder: (_) => const _AddOperatorDialog(),
    );
    if (added == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Operator_added_successfully'))),
      );
      _fetch();
    }
  }

  Widget _buildList() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Bottom space keeps the last card clear of the Add Operator button.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Text(
          _max == null
              ? tr('Operators_Total',
                  namedArgs: {'count': '${_operators.length}'})
              : tr('Operators_Of_Max', namedArgs: {
                  'count': '${_operators.length}',
                  'max': '$_max',
                }),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: _kTextMuted,
          ),
        ),
        const SizedBox(height: 12),
        if (_operators.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(
              child: Text(tr('No_operators_yet'),
                  style: const TextStyle(color: _kTextMuted)),
            ),
          )
        else
          for (final op in _operators) ...[
            _OperatorCard(op),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _OperatorCard extends StatelessWidget {
  final _Operator op;

  const _OperatorCard(this.op);

  @override
  Widget build(BuildContext context) {
    final statusColor =
        op.isActive ? const Color(0xFF15803D) : const Color(0xFF64748B);
    final joined = formatApiDate(op.createdAt);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: _kBrand.withOpacity(0.10),
            child: Text(
              op.name.isEmpty ? '?' : op.name[0].toUpperCase(),
              style: const TextStyle(
                  color: _kBrand, fontWeight: FontWeight.w700, fontSize: 17),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  op.name.isEmpty ? '-' : op.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _kTextDark,
                  ),
                ),
                if (op.phone.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(Icons.phone_outlined,
                          size: 14, color: _kTextMuted),
                      const SizedBox(width: 4),
                      Text(op.phone,
                          style: const TextStyle(
                              fontSize: 13, color: _kTextMuted)),
                    ],
                  ),
                ],
                if (joined.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    tr('Joined_On', namedArgs: {'date': joined}),
                    style: const TextStyle(fontSize: 12, color: _kTextMuted),
                  ),
                ],
              ],
            ),
          ),
          if (op.status.isNotEmpty)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                op.status,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: statusColor,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Name + phone form that creates an operator through
/// `machine_owner/create_machine_owner_operator`. Pops `true` once the
/// server confirms, so the list can refresh; stays open on failure so the
/// owner can correct the details.
class _AddOperatorDialog extends StatefulWidget {
  const _AddOperatorDialog();

  @override
  State<_AddOperatorDialog> createState() => _AddOperatorDialogState();
}

class _AddOperatorDialogState extends State<_AddOperatorDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kBrand, width: 2),
        ),
      );

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/machine_owner/create_machine_owner_operator"),
        headers: KD.headers,
        body: jsonEncode({
          "userId": UserSession.userId ?? "",
          // The API names the operator's name field `ownerName`.
          "ownerName": _nameController.text.trim(),
          "phoneNumber": _phoneController.text.trim(),
          "modules": [],
        }),
      );
      Map<String, dynamic>? body;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {
        // Non-JSON body: handled as a failure below.
      }
      if (!mounted) return;

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          body?["status"] == "success") {
        Navigator.of(context).pop(true);
        return;
      }
      await showAppMessageDialog(
        context,
        message: body?["message"]?.toString() ?? tr('Something_went_wrong'),
        isError: true,
      );
    } catch (_) {
      if (!mounted) return;
      await showAppMessageDialog(
        context,
        message: tr('Please_check_your_internet_connection'),
        isError: true,
      );
    }
    if (mounted) setState(() => _isSubmitting = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(tr('Add_Operator')),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration:
                    _decoration(tr('Operator_Name'), Icons.person_outline),
                validator: (v) => (v ?? '').trim().isEmpty
                    ? tr('Please_enter_operator_name')
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration:
                    _decoration(tr('phone_number'), Icons.phone_outlined),
                validator: (v) => (v ?? '').trim().length != 10
                    ? tr('phone_number_must_be_10_digits')
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: Text(tr('Cancel')),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _submit,
          style: ElevatedButton.styleFrom(backgroundColor: _kBrand),
          child: _isSubmitting
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : Text(tr('submit'), style: const TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
