import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../partner/partner_common.dart';
import '../services/api_config.dart';
import '../services/user_session.dart';

const _kBrand = Color(0xFF1D6C5C);
const _kTextDark = Color(0xFF1E293B);
const _kTextMuted = Color(0xFF64748B);
const _kBorder = Color(0xFFE3E8EF);

/// Machine-owner summary from `machine_owner/get_dashboard_stats`: machinery
/// totals, booking requests by status, pending requests and each operator's
/// active job count.
class MachineOwnerStatsPage extends StatefulWidget {
  /// Operators see the same stats for their own userId, minus the
  /// owner-only Operator Workload section.
  final bool forOperator;

  const MachineOwnerStatsPage({super.key, this.forOperator = false});

  @override
  State<MachineOwnerStatsPage> createState() => _MachineOwnerStatsPageState();
}

class _MachineOwnerStatsPageState extends State<MachineOwnerStatsPage> {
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

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/machine_owner/get_dashboard_stats"),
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
        setState(() {
          _data = (body?["results"] as Map?)?.cast<String, dynamic>() ?? {};
          _isLoading = false;
        });
      } else {
        setState(() {
          _error =
              body?["message"]?.toString() ?? tr('Failed_to_load_dashboard');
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

  int _count(Object? value) => parseAmount(value).round();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: _kBrand,
        foregroundColor: Colors.white,
        title: Text(
          tr('Tile_Dashboard'),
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
    final byStatus =
        (_data?['requestsByStatus'] as Map?)?.cast<String, dynamic>() ?? {};
    final pending = (_data?['pendingRequests'] as List?) ?? const [];
    final workload = (_data?['operatorWorkload'] as List?) ?? const [];

    return ListView(
      // Always scrollable so pull-to-refresh works on a short page.
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.agriculture_outlined,
                color: const Color(0xFFB45309),
                label: tr('Total_Machinery'),
                value: _count(_data?['totalMachinery']),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatCard(
                icon: Icons.check_circle_outline,
                color: const Color(0xFF15803D),
                label: tr('Available_Machinery'),
                value: _count(_data?['availableMachinery']),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _Section(
          title: tr('Requests_By_Status'),
          child: byStatus.isEmpty
              ? _EmptyLine(tr('No_requests_yet'))
              : Column(
                  children: [
                    for (final entry in byStatus.entries)
                      _CountRow(
                        label: entry.key.isEmpty ? tr('Pending') : entry.key,
                        count: _count(entry.value),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        _Section(
          title: tr('Pending_Requests'),
          trailing: pending.isEmpty ? null : '${pending.length}',
          child: pending.isEmpty
              ? _EmptyLine(tr('No_pending_requests'))
              : Column(
                  children: [
                    for (final item in pending)
                      if (item is Map)
                        _PendingRequestRow(item.cast<String, dynamic>()),
                  ],
                ),
        ),
        if (!widget.forOperator) ...[
          const SizedBox(height: 16),
          _Section(
            title: tr('Operator_Workload'),
            child: workload.isEmpty
                ? _EmptyLine(tr('No_operators_yet'))
                : Column(
                    children: [
                      for (final item in workload)
                        if (item is Map)
                          _CountRow(
                            label: (item['name'] ?? '').toString(),
                            count: _count(item['activeCount']),
                            suffix: tr('Active_Jobs'),
                            leadingIcon: Icons.person_outline,
                          ),
                    ],
                  ),
          ),
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final int value;

  const _StatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withOpacity(0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 12),
          Text(
            '$value',
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: _kTextDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: _kTextMuted),
          ),
        ],
      ),
    );
  }
}

/// White card with a heading, used for each list section.
class _Section extends StatelessWidget {
  final String title;
  final String? trailing;
  final Widget child;

  const _Section({required this.title, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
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
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _kTextDark,
                  ),
                ),
              ),
              if (trailing != null)
                Text(
                  trailing!,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: _kBrand),
                ),
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  final String text;

  const _EmptyLine(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(text, style: const TextStyle(color: _kTextMuted)),
    );
  }
}

class _CountRow extends StatelessWidget {
  final String label;
  final int count;
  final String? suffix;
  final IconData? leadingIcon;

  const _CountRow({
    required this.label,
    required this.count,
    this.suffix,
    this.leadingIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          if (leadingIcon != null) ...[
            Icon(leadingIcon, size: 20, color: _kTextMuted),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 14, color: _kTextDark),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _kBrand.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              suffix == null ? '$count' : '$count $suffix',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _kBrand,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One pending booking request. The dev account had none to inspect, so
/// this reads the same fields as the machinery orders API
/// (`machinery_type`, `work_type`, `work_date`, `farmerDetails`) and
/// leaves out any that are missing.
class _PendingRequestRow extends StatelessWidget {
  final Map<String, dynamic> item;

  const _PendingRequestRow(this.item);

  String _farmerName() {
    final farmer = item['farmerDetails'];
    if (farmer is List && farmer.isNotEmpty && farmer.first is Map) {
      final name = (farmer.first as Map)['full_name'];
      if (name is List && name.isNotEmpty) return name.first.toString();
      if (name != null) return name.toString();
    }
    return (item['farmer_name'] ?? '').toString();
  }

  @override
  Widget build(BuildContext context) {
    final title = [item['machinery_type'], item['work_type']]
        .map((v) => (v ?? '').toString().trim())
        .where((v) => v.isNotEmpty)
        .join(' · ');
    final details = [
      _farmerName(),
      formatApiDate((item['work_date'] ?? '').toString()),
    ].where((v) => v.trim().isNotEmpty).join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.schedule, size: 20, color: Color(0xFFB45309)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty
                      ? (item['order_id'] ?? tr('Pending')).toString()
                      : title,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _kTextDark),
                ),
                if (details.isNotEmpty)
                  Text(
                    details,
                    style: const TextStyle(fontSize: 12.5, color: _kTextMuted),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
