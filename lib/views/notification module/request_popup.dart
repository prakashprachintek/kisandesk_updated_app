import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../main.dart';
import '../services/api_config.dart';
import '../services/user_session.dart';
import '../../src/shared/presentation/widgets/app_message_dialog.dart';
import '../machinery/machine_owner_dashboard_page.dart';
import '../home/listmymachines.dart';
import '../home/HomePage.dart';
import '../machinery/machine_request_orders_page.dart';
import 'notification_data.dart';
import 'ringtone_service.dart';

class RequestPopup extends StatefulWidget {
  final NotificationData notificationData;

  const RequestPopup({super.key, required this.notificationData});

  @override
  State<RequestPopup> createState() => _RequestPopupState();
}

class _RequestPopupState extends State<RequestPopup> {
  bool loading = false;

  /// What the popup shows: the push data, filled in from the order itself
  /// when the push arrived without the job details.
  late NotificationData _details = widget.notificationData;
  bool _loadingDetails = false;

  @override
  void initState() {
    super.initState();
    if (_details.isMissingDetails) _loadDetails();
  }

  /// The machine_request_order push only carries the request id and a
  /// title/body, so look the order up in this user's request orders.
  Future<void> _loadDetails() async {
    final reqId = _details.reqId;
    // The body names the order code, e.g. "... request (H586459) - ...".
    final code =
        RegExp(r'\(([A-Za-z0-9]+)\)').firstMatch(_details.body)?.group(1) ?? '';
    if (reqId.isEmpty && code.isEmpty) return;

    setState(() => _loadingDetails = true);
    try {
      final res = await http
          .post(
            Uri.parse(
                '${KD.api}/machine_request_order/fetch_machine_request_orders'),
            headers: KD.headers,
            body: jsonEncode({
              'userId': UserSession.userId ?? '',
              'currentPage': 1,
              'pageSize': 50,
              'status': '',
            }),
          )
          .timeout(const Duration(seconds: 20));
      final decoded = jsonDecode(res.body);
      if (decoded is! Map || decoded['status'] != 'success') return;
      final match = ((decoded['results'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .where((o) {
        final id = (o['_id'] ?? '').toString();
        final orderCode = (o['order_code'] ?? '').toString();
        return (reqId.isNotEmpty && (id == reqId || orderCode == reqId)) ||
            (code.isNotEmpty && orderCode == code);
      }).firstOrNull;
      if (match == null || !mounted) return;
      setState(() => _details = _details.mergeMissing(_fromOrder(match)));
    } catch (e) {
      debugPrint('RequestPopup: could not load order details: $e');
    } finally {
      if (mounted) setState(() => _loadingDetails = false);
    }
  }

  NotificationData _fromOrder(Map<String, dynamic> o) {
    String text(Object? v) {
      final s = (v ?? '').toString().trim();
      return s == 'null' ? '' : s;
    }

    final types = o['machine_type'];
    final workType = text(o['work_type']).isNotEmpty
        ? text(o['work_type'])
        : (types is List ? types.join(', ') : text(types));

    final rawDate = text(o['work_date']);
    final parsedDate = DateTime.tryParse(rawDate);
    final workDate = parsedDate == null
        ? rawDate
        : DateFormat('dd-MM-yyyy').format(parsedDate.toLocal());

    // The API sends a bare number; the unit is in rate_type ("Per Acre").
    var qty = text(o['work_in_quantity']);
    final unit =
        text(o['rate_type']).toLowerCase().replaceFirst('per', '').trim();
    if (qty.isNotEmpty && unit.isNotEmpty && double.tryParse(qty) != null) {
      qty = '$qty $unit';
    }

    return NotificationData(
      title: '',
      body: '',
      reqId: text(o['_id']),
      machineryType: text(o['machine_name']),
      workType: workType,
      workDate: workDate,
      description: text(o['description']),
      workInQuantity: qty,
      farmerName: text(o['farmer_name']),
      phone: text(o['farmer_phone']),
      createdAt: DateTime.now(),
    );
  }

  @override
  void dispose() {
    // Tied to the widget's lifecycle instead of duplicated at every close
    // path (Ignore, back button, Accept) — guarantees it fires exactly
    // once no matter how the popup goes away.
    RingtoneService.stop();
    super.dispose();
  }

  /// Ignore / back button — just dismiss, no backend call, no navigation.
  void _close() {
    Navigator.of(context).pop();
  }

  Future<void> _action(String status) async {
    final requestId = _details.reqId;
    // The server crashes (HTML error page) on a missing/invalid id, which
    // used to surface as a misleading "check your internet" message.
    if (!RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(requestId)) {
      debugPrint('RequestPopup: invalid requestId "$requestId"');
      showAppMessageDialog(
        context,
        message: tr('Something_went_wrong'),
        isError: true,
      );
      return;
    }

    setState(() => loading = true);

    try {
      final http.Response res;
      try {
        res = await http
            .post(
              Uri.parse(
                  '${KD.api}/machine_request_order/respond_to_request'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'userId': UserSession.userId,
                'requestId': requestId,
                // API expects "Accepted" / "Rejected".
                'response': status == 'accepted' ? 'Accepted' : 'Rejected',
              }),
            )
            .timeout(const Duration(seconds: 20));
      } catch (e) {
        // Only a failed/timed-out request is a connectivity problem.
        debugPrint('RequestPopup: request failed: $e');
        if (mounted) {
          showAppMessageDialog(
            context,
            message: tr('Please_check_your_internet_connection'),
            isError: true,
          );
        }
        return;
      }

      Map<String, dynamic> data;
      try {
        data = (jsonDecode(res.body) as Map).cast<String, dynamic>();
      } catch (_) {
        debugPrint('RequestPopup: non-JSON response ${res.statusCode}');
        data = {'status': 'failed'};
      }

      if (data['status'] == 'success') {
        if (!mounted) return;
        Navigator.of(context).pop(); // close popup

        if (status == 'accepted' &&
            (UserSession.isExternalMachineOwner ||
                UserSession.isExternalMachineOperator)) {
          // Machine owners and their operators land on Machine Orders.
          final rootContext = MyApp.navigatorKey.currentContext;
          if (rootContext != null) {
            await showAppMessageDialog(
              rootContext,
              message: tr('Request_accepted_successfully'),
            );
            if (rootContext.mounted) {
              final navigator = Navigator.of(rootContext);
              navigator.pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => HomePage()),
                (route) => false,
              );
              navigator.push(
                MaterialPageRoute(
                    builder: (_) => const MachineRequestOrdersPage()),
              );
            }
          }
        } else if (status == 'accepted') {
          // The owner may currently be browsing as Farmer when this
          // arrives — accepting a machine request always lands them on
          // the Partner module's request dashboard either way.
          if (!UserSession.isPartnerMode) {
            await UserSession.setRole(UserSession.kRolePartner);
          }

          final rootContext = MyApp.navigatorKey.currentContext;
          if (rootContext != null) {
            await showAppMessageDialog(
              rootContext,
              message: tr('Request_accepted_successfully'),
            );
            if (rootContext.mounted) {
              // Reset to the Machine Partner dashboard first (so the
              // request dashboard isn't left with no navigation history,
              // and there's a sensible place for it and the app-bar back
              // button to go), then push the dashboard on top of it.
              final navigator = Navigator.of(rootContext);
              navigator.pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const ListMyMachinesPage()),
                (route) => false,
              );
              navigator.push(
                MaterialPageRoute(
                    builder: (_) => const MachineOwnerDashboardPage()),
              );
            }
          }
        }
        return;
      }

      if (mounted) {
        // conflict: already taken by someone else or no longer exists —
        // nothing left to act on, so close the popup behind the message.
        if (data['conflict'] == true) Navigator.of(context).pop();
        final rootContext = MyApp.navigatorKey.currentContext ?? context;
        showAppMessageDialog(
          rootContext,
          message: data['message']?.toString() ?? tr('Something_went_wrong'),
          isError: true,
        );
      }
    } catch (e) {
      // Something after a successful accept (navigation etc.) failed —
      // the backend call itself already went through.
      debugPrint('RequestPopup: error after response: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _details;

    return PopScope(
      canPop: true,
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              /// TITLE
              Text(
                tr('New_Request'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 12),

              /// FARMER
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE8F5E9),
                  child: Icon(Icons.person, color: Color(0xFF2E7D67)),
                ),
                title: Text(n.farmerName.isNotEmpty ? n.farmerName : n.body),
                subtitle: n.farmerName.isNotEmpty ? Text(n.body) : null,
              ),

              const Divider(),

              /// DETAILS
              if (_loadingDetails)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else ...[
                _row(tr('Machine'), n.machineryType),
                _row(tr('Work'), n.workType),
                _row(tr('Date'), n.workDate),
                _row(tr('Qty'), n.workInQuantity),
              ],

              const SizedBox(height: 16),

              /// BUTTONS
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      onPressed: loading ? null : _close,
                      child: Text(tr('Ignore')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2E7D67),
                      ),
                      onPressed: loading ? null : () => _action('accepted'),
                      child: Text(tr('Accept')),
                    ),
                  ),
                ],
              ),

              if (loading)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: CircularProgressIndicator(),
                )
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text("$title: ",
              style: const TextStyle(fontWeight: FontWeight.bold)),
          Expanded(child: Text(value.isEmpty ? '-' : value)),
        ],
      ),
    );
  }
}
