import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'partner_common.dart';

const _kBrand = Color(0xFF1D6C5C);
const _kTextDark = Color(0xFF1E293B);
const _kTextMuted = Color(0xFF64748B);
const _kBorder = Color(0xFFE3E8EF);

/// Store Users for a retailer super admin: the store's admins and
/// delivery people from `store/get_store_admins`, with how many of each
/// the plan allows.
class StoreUsersPage extends StatefulWidget {
  const StoreUsersPage({super.key});

  @override
  State<StoreUsersPage> createState() => _StoreUsersPageState();
}

class _StoreUsersPageState extends State<StoreUsersPage> {
  List<Map<String, dynamic>> _users = [];
  Map<String, dynamic> _counts = {};
  Map<String, dynamic> _limits = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    String? error;
    try {
      final response = await http
          .post(Uri.parse('${KD.api}/store/get_store_admins'),
              headers: KD.headers,
              body: jsonEncode({'userId': UserSession.userId ?? ''}))
          .timeout(const Duration(seconds: 20));
      final body = jsonDecode(response.body);
      if (response.statusCode == 200 &&
          body is Map &&
          body['status'] == 'success') {
        _users = ((body['results'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .where((u) => u['is_delete'] != true)
            .toList();
        _counts = (body['counts'] as Map?)?.cast<String, dynamic>() ?? {};
        _limits = (body['limits'] as Map?)?.cast<String, dynamic>() ?? {};
      } else {
        error = (body is Map ? body['message']?.toString() : null) ??
            tr('Something_went_wrong');
      }
    } catch (_) {
      error = tr('Please_check_your_internet_connection');
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
    });
  }

  String _roleLabel(String role) {
    switch (role.toLowerCase()) {
      case 'admin':
        return tr('Role_admin');
      case 'delivery_person':
        return tr('Role_delivery_person');
      case 'super_admin':
        return tr('Role_super_admin');
    }
    return role;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: _kBrand,
        foregroundColor: Colors.white,
        title: Text(tr('Tile_Store_Users'),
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
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    children: [
                      Row(
                        children: [
                          _countCard(tr('Role_admin'), 'admin',
                              Icons.admin_panel_settings_outlined,
                              const Color(0xFF2563EB)),
                          const SizedBox(width: 12),
                          _countCard(tr('Role_delivery_person'),
                              'delivery_person', Icons.local_shipping_outlined,
                              const Color(0xFFD9730D)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_users.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 60),
                          child: Center(
                            child: Text(tr('No_store_users'),
                                style: const TextStyle(color: _kTextMuted)),
                          ),
                        )
                      else
                        ..._users.map(_userCard),
                    ],
                  ),
                ),
    );
  }

  Widget _countCard(String label, String key, IconData icon, Color color) {
    final used = parseAmount(_counts[key]).round();
    final limit = parseAmount(_limits[key]).round();
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _kBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(limit > 0 ? '$used / $limit' : '$used',
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _kTextDark)),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(fontSize: 12, color: _kTextMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _userCard(Map<String, dynamic> u) {
    String text(Object? v) => (v ?? '').toString().trim();
    final name = '${text(u['first_name'])} ${text(u['last_name'])}'.trim();
    final phone = text(u['phone_number']);
    final role = text(u['role']);
    final status = text(u['status']);
    final active = status.toLowerCase() == 'active';
    final created = DateTime.tryParse(text(u['created_at']));
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: const Color(0xFFE8F5E9),
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                style: const TextStyle(
                    color: _kBrand, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name.isEmpty ? tr('Unknown') : name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: _kTextDark)),
                if (phone.isNotEmpty)
                  Text(phone,
                      style: const TextStyle(
                          fontSize: 12.5, color: _kTextMuted)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (role.isNotEmpty)
                      _chip(_roleLabel(role), const Color(0xFF2563EB)),
                    if (status.isNotEmpty)
                      _chip(
                          tr(status),
                          active
                              ? const Color(0xFF15803D)
                              : const Color(0xFFBE123C)),
                    if (created != null)
                      _chip(DateFormat('dd MMM yyyy').format(created.toLocal()),
                          _kTextMuted),
                  ],
                ),
              ],
            ),
          ),
          if (phone.isNotEmpty)
            IconButton(
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
              icon: const Icon(Icons.call, color: _kBrand),
            ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
      );
}
