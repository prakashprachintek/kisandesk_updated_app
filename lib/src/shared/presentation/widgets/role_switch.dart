import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mainproject1/views/fertilizers/fertilizer_delivery_requests_screen.dart';
import 'package:mainproject1/views/home/listmymachines.dart';
import 'package:mainproject1/views/partner/fpo_agro_partner_home_page.dart';
import 'package:mainproject1/views/partner/kisandesk_admin_dashboard.dart';
import 'package:mainproject1/views/partner/partner_account_pending_page.dart';
import 'package:mainproject1/views/services/api_config.dart';
import 'package:mainproject1/views/services/role_menu_service.dart';
import 'package:mainproject1/views/services/user_session.dart';

/// Resolves and caches this user's store scope (userId/storeId/userType)
/// via `user/get_admin_user_by_phone`, so every store-scoped API call the
/// FPO/Agro Partner screens make (fetch_fertilizer_orders,
/// fetch_fertilizer_list_new, search_farmers, ...) can reuse it instead of
/// each re-fetching it. Best-effort — never blocks navigation on it: if it
/// fails, the FPO/Agro dashboards just show their own "switch again"
/// prompt instead of the data they need. Public so HomePage's Dealer/
/// Retailer dashboard tiles can call it directly before pushing an
/// Inventory/Sales/Credit screen, not just [switchToPartnerMode].
Future<void> resolvePartnerStoreInfo() async {
  // Store super admins (e.g. a Retailer's super_admin): use their store
  // list, like the web panel, not the phone lookup / login store_id.
  if (RoleMenuService.isStoreSuperAdmin &&
      await RoleMenuService.resolveSuperAdminStore() != null) {
    return;
  }
  final phone = UserSession.user?['phone']?.toString();
  if (phone == null || phone.isEmpty) return;

  try {
    final response = await http.post(
      Uri.parse("${KD.api}/user/get_admin_user_by_phone"),
      headers: KD.headers,
      body: jsonEncode({"phoneNumber": phone}),
    );
    final data = jsonDecode(response.body);
    if (response.statusCode != 200 || data["status"] != "success") return;
    final results = data["results"] as Map<String, dynamic>?;
    if (results == null) return;

    await UserSession.setPartnerStoreInfo(
      adminUserId: (results['_id'] ?? '').toString(),
      storeId: (results['store_id'] ?? '').toString(),
      userType: (results['user_type'] ?? '').toString(),
    );
  } catch (_) {
    // Best-effort — Machine Partner still works without store scope.
  }
}

/// Resolves the Partner dashboard a user should land on, purely from
/// `UserSession.accountCategory` (`verify_otp`'s `result.user_category`).
/// `role` no longer affects routing — every account, elevated or not, is
/// routed by category alone.
///
///  - "Dealer" / "Retailer" -> FPO/Agro Partner home (Inventory + Sales +
///    Credit dashboards).
///  - "Delivery" -> the delivery-requests screen.
///  - "Machine partner" -> the self-service machine list.
///  - "internal" (Kisandesk's own staff, e.g. `user_type: "Kisandesk"`) ->
///    the (currently empty) KisanDesk Admin Dashboard.
///  - Anything else / missing -> a simple "account not set up" page.
///
/// Synchronous and side-effect free, so it's safe to call from a widget's
/// build method (app startup, post-login redirect) as well as from
/// [switchToPartnerMode]. Store-scope data (partnerStoreId etc.) is
/// resolved separately by [switchToPartnerMode]/[resolvePartnerStoreInfo]
/// — if it's missing when the FPO/Agro dashboard loads, it shows its own
/// "switch again" prompt rather than failing outright.
Widget resolvePartnerDestination() {
  final category = (UserSession.accountCategory ?? '').toLowerCase();

  if (category == 'dealer' || category == 'retailer') {
    return const FpoAgroPartnerHomePage();
  } else if (category == 'delivery') {
    return DeliveryRequestsScreen(
      deliveryPartnerId: UserSession.userId ?? '',
    );
  } else if (category == 'machine partner' || category == 'machine') {
    return const ListMyMachinesPage();
  } else if (category == 'internal') {
    return const KisanDeskAdminDashboard();
  }
  return const PartnerAccountPendingPage();
}

/// Switches the current user into Partner mode and routes them straight to
/// their dashboard, resolved by [resolvePartnerDestination].
Future<void> switchToPartnerMode(BuildContext context) async {
  await resolvePartnerStoreInfo();
  await UserSession.setRole(UserSession.kRolePartner);
  if (!context.mounted) return;

  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => resolvePartnerDestination()),
    (route) => false,
  );
}
