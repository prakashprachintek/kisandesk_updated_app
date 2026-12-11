import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'user_session.dart';

/// One entry of `role_menu/get_role_menu`: the modules this user may open,
/// in the order an admin arranged them on the web panel.
class RoleMenuItem {
  final String label;
  final String route;
  final String permission; // "write" | "read"

  const RoleMenuItem(this.label, this.route, this.permission);

  bool get canWrite => permission.toLowerCase() != 'read';
}

/// Role-based menu access, the same call the web panel makes after login.
/// The result is kept in the session (cleared on logout) so the home
/// screen can draw tiles offline; it's refreshed on login and whenever the
/// home screen opens, so menu changes made on the web show up without a
/// re-login.
class RoleMenuService {
  RoleMenuService._();

  static const _kSessionKey = 'roleMenu';

  /// Farmers keep their fixed home tiles; their menu isn't role-managed.
  static bool get _applies => !UserSession.isFarmerCategory;

  /// Cached menu, or null when never fetched / not applicable (callers then
  /// use the built-in tiles).
  static List<RoleMenuItem>? get cached {
    if (!_applies) return null;
    final raw = UserSession.currentUser?[_kSessionKey];
    if (raw is! List) return null;
    return raw
        .whereType<Map>()
        .map((m) => RoleMenuItem(
              (m['label'] ?? '').toString(),
              (m['route'] ?? '').toString(),
              (m['permission'] ?? 'write').toString(),
            ))
        .where((m) => m.route.isNotEmpty)
        .toList();
  }

  /// Super admins of a store business (not machine owners) work on one of
  /// their stores, picked from `admin/get_store_list` — the web panel uses
  /// the first one. Their login's `store_id` can point at a different
  /// store, so it must not be used for them.
  static bool get isStoreSuperAdmin =>
      (UserSession.accountRole ?? '').trim().toLowerCase() == 'super_admin' &&
      !UserSession.isExternalMachineOwner &&
      (UserSession.accountCategory ?? '').trim().toLowerCase() !=
          'machine_owner';

  /// For [isStoreSuperAdmin] accounts: fetches the store list and caches
  /// the first store as the partner store scope. Returns its id, or null
  /// on failure (callers keep their fallback).
  static Future<String?> resolveSuperAdminStore() async {
    if (!isStoreSuperAdmin) return null;
    final userId = UserSession.userId;
    if (userId == null || userId.isEmpty) return null;
    try {
      final response = await http
          .post(Uri.parse('${KD.api}/admin/get_store_list'),
              headers: KD.headers, body: jsonEncode({'userId': userId}))
          .timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(response.body);
      if (response.statusCode != 200 ||
          decoded is! Map ||
          decoded['status'] != 'success') {
        return null;
      }
      final stores = (decoded['results'] as List?)?.whereType<Map>().toList();
      final storeId = (stores == null || stores.isEmpty)
          ? ''
          : (stores.first['_id'] ?? '').toString();
      if (storeId.isEmpty) return null;
      await UserSession.setPartnerStoreInfo(
        adminUserId: userId,
        storeId: storeId,
        // Empty: falls back to the login's own user type, which the
        // server accepts for this store.
        userType: '',
      );
      return storeId;
    } catch (e) {
      debugPrint('get_store_list failed: $e');
      return null;
    }
  }

  /// Fetches and stores the menu. Returns true when it changed. Failures
  /// keep whatever was cached before.
  static Future<bool> refresh() async {
    if (!_applies) return false;
    final userId = UserSession.userId;
    final role = UserSession.accountRole?.trim() ?? '';
    if (userId == null || userId.isEmpty || role.isEmpty) return false;

    final body = <String, dynamic>{'role': role, 'userId': userId};
    if (role == 'admin') {
      final storeId = UserSession.currentUser?['store_id']?.toString() ?? '';
      if (storeId.isNotEmpty) body['storeId'] = storeId;
    } else if (isStoreSuperAdmin) {
      // Same as the web panel: the menu is per store.
      final storeId =
          await resolveSuperAdminStore() ?? UserSession.partnerStoreId;
      if (storeId != null && storeId.isNotEmpty) body['storeId'] = storeId;
    }

    try {
      final response = await http
          .post(Uri.parse('${KD.api}/role_menu/get_role_menu'),
              headers: KD.headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(response.body);
      if (response.statusCode != 200 ||
          decoded is! Map ||
          decoded['status'] != 'success') {
        return false;
      }
      final menu = ((decoded['results'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => {
                'label': (m['label'] ?? '').toString(),
                'route': (m['route'] ?? '').toString(),
                'permission': (m['permission'] ?? 'write').toString(),
              })
          .toList();
      final before = jsonEncode(UserSession.currentUser?[_kSessionKey]);
      await UserSession.setUser({_kSessionKey: menu});
      return before != jsonEncode(menu);
    } catch (e) {
      debugPrint('get_role_menu failed: $e');
      return false;
    }
  }
}
