import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import '../notification module/notification_data.dart';
import '../notification module/notification_page.dart';
import '../home/listmymachines.dart';
import 'mytransactionspage.dart';

const _kBrandColor = Color(0xFF2E7D67);

/// A single incoming machinery booking request, as returned by
/// `get_machinary_orders` (type: "orders") for the logged-in owner — this
/// is the same bulk endpoint MyTransactionsPage uses, so status comes
/// back directly instead of needing a per-request follow-up call.
class _MachineRequest {
  final String id;
  final String orderId;
  final String farmerName;
  final String phone;
  final String machineryType;
  final String workType;
  final String workDate;
  final String quantity;
  final String description;
  final String status;
  final DateTime createdAt;

  const _MachineRequest({
    required this.id,
    required this.orderId,
    required this.farmerName,
    required this.phone,
    required this.machineryType,
    required this.workType,
    required this.workDate,
    required this.quantity,
    required this.description,
    required this.status,
    required this.createdAt,
  });

  /// The backend leaves `status` blank until the owner acts on a request —
  /// treat that as "Pending" everywhere in the UI.
  String get normalizedStatus => status.trim().isEmpty ? 'Pending' : status;

  factory _MachineRequest.fromJson(Map<String, dynamic> item) {
    final farmer = item['farmerDetails'];
    String fullName = '';
    String phone = '';
    if (farmer is List && farmer.isNotEmpty) {
      final data = farmer[0];
      final nameData = data['full_name'];
      final phoneData = data['phone'];
      fullName = (nameData is List && nameData.isNotEmpty)
          ? nameData.first.toString()
          : '';
      phone = (phoneData is List && phoneData.isNotEmpty)
          ? phoneData.first.toString()
          : '';
    }

    return _MachineRequest(
      id: (item['_id'] ?? '').toString(),
      orderId: (item['order_id'] ?? '').toString(),
      farmerName: fullName,
      phone: phone,
      machineryType: (item['machinery_type'] ?? '').toString(),
      workType: (item['work_type'] ?? '').toString(),
      workDate: (item['work_date'] ?? '').toString(),
      quantity: (item['work_in_quantity'] ?? '').toString(),
      description: (item['description'] ?? '').toString(),
      status: (item['status'] ?? '').toString(),
      createdAt:
          DateTime.tryParse(item['created_at']?.toString() ?? '') ??
              DateTime.now(),
    );
  }

  NotificationData toNotificationData() {
    return NotificationData(
      title: '',
      body: description,
      reqId: id,
      machineryType: machineryType,
      workType: workType,
      workDate: workDate,
      description: description,
      workInQuantity: quantity,
      farmerName: farmerName,
      phone: phone,
      read: true,
      createdAt: createdAt,
    );
  }
}

const _kStatusFilters = ['All', 'Pending', 'Accepted', 'Rejected', 'Completed'];

/// Landing page for the Machine Partner module. Shows the machinery
/// booking requests sent to this owner by default — Machinery List and
/// Transactions live behind icon buttons in the app bar instead of being
/// separate default screens, since reviewing incoming requests is the
/// thing an owner needs to act on first.
class MachineOwnerDashboardPage extends StatefulWidget {
  const MachineOwnerDashboardPage({super.key});

  @override
  State<MachineOwnerDashboardPage> createState() =>
      _MachineOwnerDashboardPageState();
}

class _MachineOwnerDashboardPageState
    extends State<MachineOwnerDashboardPage> {
  List<_MachineRequest> _requests = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  String _statusFilter = 'All';
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchRequests();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchRequests() async {
    try {
      setState(() {
        _isLoading = true;
        _error = null;
      });

      final response = await http
          .post(
            Uri.parse('${KD.api}/app/get_machinary_orders'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'userId': UserSession.userId, 'type': 'orders'}),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['status'] == 'success') {
        final results = (data['results'] as List? ?? [])
            .map((e) => _MachineRequest.fromJson(e as Map<String, dynamic>))
            .toList();
        results.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        setState(() => _requests = results);
      } else {
        setState(() => _error = data['message'] ?? tr('Something_went_wrong'));
      }
    } catch (e) {
      setState(() => _error = tr('Please_check_your_internet_connection'));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'accepted':
        return Colors.green;
      case 'rejected':
      case 'cancel':
      case 'ignored':
        return Colors.red;
      case 'completed':
        return Colors.blue;
      default:
        return Colors.orange;
    }
  }

  List<_MachineRequest> get _visibleRequests {
    final query = _searchQuery.trim().toLowerCase();
    return _requests.where((r) {
      final matchesStatus = _statusFilter == 'All' ||
          r.normalizedStatus.toLowerCase() == _statusFilter.toLowerCase();
      final matchesSearch = query.isEmpty ||
          r.farmerName.toLowerCase().contains(query) ||
          r.phone.toLowerCase().contains(query);
      return matchesStatus && matchesSearch;
    }).toList();
  }

  Widget _requestCard(_MachineRequest r) {
    final statusColor = _statusColor(r.normalizedStatus);
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              NotificationPage(notificationData: r.toNotificationData()),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CircleAvatar(
              radius: 22,
              backgroundColor: Color(0xFFE8F5E9),
              child: Icon(Icons.person, color: _kBrandColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          r.farmerName.isEmpty ? tr('Unknown') : r.farmerName,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          r.normalizedStatus,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (r.phone.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.phone, size: 13, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(
                          r.phone,
                          style: const TextStyle(
                              fontSize: 12.5, color: Colors.grey),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      if (r.machineryType.isNotEmpty)
                        _infoChip(Icons.agriculture_outlined, r.machineryType),
                      if (r.workType.isNotEmpty)
                        _infoChip(Icons.build_outlined, r.workType),
                      if (r.workDate.isNotEmpty)
                        _infoChip(Icons.event_outlined, r.workDate),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: Colors.grey[700]),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 12, color: Colors.grey[700])),
      ],
    );
  }

  Widget _navAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 28),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        backgroundColor: _kBrandColor,
        toolbarHeight: 68,
        title: Text(
          tr('Request_List'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          _navAction(
            icon: Icons.agriculture_outlined,
            label: tr('Machinery'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ListMyMachinesPage()),
            ),
          ),
          _navAction(
            icon: Icons.receipt_long_outlined,
            label: tr('Transactions'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MyTransactionsPage()),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: tr('Search_by_farmer_name_or_phone'),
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
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: _kStatusFilters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final filter = _kStatusFilters[index];
                final label = filter == 'All' ? tr('All') : tr(filter);
                final selected = filter == _statusFilter;
                return ChoiceChip(
                  label: Text(label),
                  selected: selected,
                  onSelected: (_) => setState(() => _statusFilter = filter),
                  selectedColor: _kBrandColor,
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
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!,
                                style: TextStyle(color: Colors.grey[700])),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: _fetchRequests,
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: _kBrandColor),
                              child: Text(tr('retry'),
                                  style:
                                      const TextStyle(color: Colors.white)),
                            ),
                          ],
                        ),
                      )
                    : _visibleRequests.isEmpty
                        ? Center(
                            child: Text(tr('No_requests_yet'),
                                style: TextStyle(color: Colors.grey[600])),
                          )
                        : RefreshIndicator(
                            onRefresh: _fetchRequests,
                            child: ListView.builder(
                              padding:
                                  const EdgeInsets.only(top: 4, bottom: 20),
                              itemCount: _visibleRequests.length,
                              itemBuilder: (_, i) =>
                                  _requestCard(_visibleRequests[i]),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
