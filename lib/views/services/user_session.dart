import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

/// Centralized user session management with:
/// - In-memory caching
/// - Persistent storage via SharedPreferences
/// - Synchronized state between memory and disk
class UserSession {
  // In-memory cache to avoid repeated SharedPreferences reads
  static Map<String, dynamic>? currentUser;

  /// Hive boxes used for local listing caches across the app — cleared on
  /// logout along with everything else so the next user never sees a
  /// previous user's cached data.
  static const _hiveBoxesToClear = [
    'market_posts_box',
    'my_posts_box',
    'mandi_rates_box',
  ];

  /// SharedPreferences keys that are device/app-level settings, not tied to
  /// the logged-in user — preserved across logout instead of being wiped.
  static const _prefsKeysToPreserve = {'locale'};

  static Future<void> setUser(Map<String, dynamic> userData) async {
    final prefs = await SharedPreferences.getInstance();

    // Load existing user (if any)
    String? existingJson = prefs.getString('userData');
    Map<String, dynamic> mergedData = {};

    if (existingJson != null) {
      try {
        mergedData = jsonDecode(existingJson);
      } catch (_) {
        // If existing data is corrupted, ignore it
        mergedData = {};
      }
    }

    // Merge old + new data (new values overwrite old ones)
    mergedData.addAll(userData);

    _normalizeFieldAliases(mergedData);

    // Update in-memory + persistent
    currentUser = mergedData;
    await prefs.setString('userData', jsonEncode(mergedData));
  }

  /// Some backend records — notably internal/Kisandesk-staff accounts
  /// (`user_category: "internal"`) — use `first_name`/`last_name` and
  /// `phone_number` instead of the `full_name`/`phone` keys every screen
  /// in the app reads (UserSession.user?['full_name'], ?['phone']).
  /// Normalizing here, once, at the point data enters the session means
  /// every existing call site keeps working regardless of which shape a
  /// given endpoint/account sent — rather than patching every read site.
  static void _normalizeFieldAliases(Map<String, dynamic> data) {
    final hasFullName = (data['full_name']?.toString().trim() ?? '').isNotEmpty;
    if (!hasFullName) {
      final combinedName = [data['first_name'], data['last_name']]
          .where((part) => (part?.toString().trim() ?? '').isNotEmpty)
          .map((part) => part.toString().trim())
          .join(' ');
      if (combinedName.isNotEmpty) data['full_name'] = combinedName;
    }

    final hasPhone = (data['phone']?.toString().trim() ?? '').isNotEmpty;
    if (!hasPhone &&
        (data['phone_number']?.toString().trim() ?? '').isNotEmpty) {
      data['phone'] = data['phone_number'];
    }
  }

  /// Loads user from disk to memory (call at app startup)
  /// Silent failure - returns null if no user exists/corrupted data
  static Future<void> loadUserFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final userString = prefs.getString('userData');
    if (userString != null) {
      try {
        currentUser = jsonDecode(userString); // May throw on malformed JSON
      } catch (_) {
        await prefs.remove('userData'); // Clean corrupt data
      }
    }
  }

  /// Accessors with null safety:
  static Map<String, dynamic>? get user => currentUser; // Full data access

  /// Primary ID accessor (most commonly used field)
  /// Usage: `UserSession.userId` (returns null if logged out)
  static String? get userId =>
      currentUser?['_id']; // Assumes MongoDB-style '_id'

  // ---------------------------------------------------------------------
  // Role switching (Farmer / Partner)
  // ---------------------------------------------------------------------
  static const String kRoleFarmer = 'farmer';
  static const String kRolePartner = 'partner';

  /// Active role for this session. Stored inside the same `userData` blob
  /// as everything else, so it naturally resets to Farmer on logout (it's
  /// wiped along with the rest of userData) — matching "Farmer is the
  /// default role" — while still surviving app restarts within a session.
  static String get currentRole =>
      (currentUser?['currentRole'] as String?) ?? kRoleFarmer;

  static bool get isPartnerMode => currentRole == kRolePartner;

  static Future<void> setRole(String role) async {
    await setUser({'currentRole': role});
  }

  /// Account role as returned by the backend's `verify_otp` response
  /// (`result.role`, e.g. "farmer", "super_admin", "god_admin"). Distinct
  /// from [currentRole], which is the user's own Farmer/Partner UI toggle
  /// — this reflects what the backend actually registered the account as.
  /// Used to decide whether the Partner tile is offered on the home screen.
  /// Does not affect which Partner dashboard is shown — see
  /// [accountCategory] for that.
  static String? get accountRole => currentUser?['role'] as String?;

  /// Partner category as returned by `verify_otp` (`result.user_category`,
  /// e.g. "Dealer", "Retailer", "Delivery", "Machine partner", or
  /// "internal" for Kisandesk's own staff). Drives which Partner dashboard
  /// `resolvePartnerDestination`/`switchToPartnerMode` send the user
  /// straight to.
  static String? get accountCategory =>
      currentUser?['user_category'] as String?;

  /// `user_type: "External"` + `user_category: "Machine_owner"` +
  /// `role: "super_admin"` accounts get the machine-owner tiles on
  /// HomePage (Dashboard / Machineries / Machine Orders / Operators).
  static bool get isExternalMachineOwner {
    String normalized(Object? value) =>
        value?.toString().trim().toLowerCase() ?? '';
    return normalized(accountCategory) == 'machine_owner' &&
        normalized(currentUser?['user_type']) == 'external' &&
        normalized(accountRole) == 'super_admin';
  }

  /// `user_type: "External"` + `user_category: "Machine_owner"` +
  /// `role: "operator"` accounts get only Dashboard / Machine Orders tiles
  /// on HomePage.
  static bool get isExternalMachineOperator {
    String normalized(Object? value) =>
        value?.toString().trim().toLowerCase() ?? '';
    return normalized(accountCategory) == 'machine_owner' &&
        normalized(currentUser?['user_type']) == 'external' &&
        normalized(accountRole) == 'operator';
  }

  /// `user_type: "External"` + `user_category: "Retailer"` accounts get the
  /// extra Preorder / Order Ledger / Main Dashboard tiles on HomePage.
  static bool get isExternalRetailer {
    String normalized(Object? value) =>
        value?.toString().trim().toLowerCase() ?? '';
    return normalized(accountCategory) == 'retailer' &&
        normalized(currentUser?['user_type']) == 'external';
  }

  /// Whether this is a plain Farmer account, checked in order against
  /// `user_category`, then `role`, then the legacy `legacy_user_type`
  /// field (falling through whichever of these `verify_otp` happened to
  /// send) — and defaulting to Farmer if none of them are present, so an
  /// old/legacy session predating these fields isn't suddenly treated as
  /// a Partner account. Used to hide the farmer-only categories section
  /// on HomePage for every other account (Dealer/Retailer/Delivery/
  /// Machine partner/internal) — see HomePage's `_buildCategoriesGrid`
  /// call site and its drawer's Partner Dashboard entry.
  static bool get isFarmerCategory {
    for (final value in [
      accountCategory,
      accountRole,
      currentUser?['legacy_user_type'] as String?,
    ]) {
      final normalized = value?.trim().toLowerCase();
      if (normalized != null && normalized.isNotEmpty) {
        return normalized == kRoleFarmer;
      }
    }
    return true;
  }

  // ---------------------------------------------------------------------
  // FPO/Agro Partner store scope — resolved once via
  // `user/get_admin_user_by_phone` when switching into Partner mode, then
  // cached here so every store-scoped API call (fetch_fertilizer_orders,
  // fetch_fertilizer_list_new, search_farmers, ...) can reuse it without
  // re-fetching. Stored inside the same `userData` blob as everything
  // else, so it resets on logout along with the rest of the session.
  //
  // If that lookup fails (e.g. a Retailer/Dealer account that exists only
  // in the users collection, for which `get_admin_user_by_phone` returns
  // "Admin user not found"), each getter falls back to the logged-in
  // user's own `verify_otp` fields — `_id`, `store_id`/`stores`, and
  // `legacy_user_type` — which are the same values the web admin sends.
  // ---------------------------------------------------------------------
  static String? get partnerAdminUserId =>
      _firstNonEmpty([currentUser?['partnerAdminUserId'], currentUser?['_id']]);
  /// For super admins the login's `store_id` can differ from the store
  /// they actually run (`stores`, which matches `admin/get_store_list`),
  /// so `stores` comes first for them.
  static String? get partnerStoreId {
    final superAdmin =
        (accountRole ?? '').trim().toLowerCase() == 'super_admin';
    final listed = (currentUser?['stores'] as List?)?.firstOrNull;
    return _firstNonEmpty([
      currentUser?['partnerStoreId'],
      if (superAdmin) listed,
      currentUser?['store_id'],
      listed,
    ]);
  }
  static String? get partnerUserType => _firstNonEmpty([
        currentUser?['partnerUserType'],
        currentUser?['legacy_user_type'],
        currentUser?['user_type'],
      ]);

  /// Store details from the `verify_otp` login response, shown on the
  /// sales invoice header and support line.
  static String? get storeName => _firstNonEmpty([currentUser?['store_name']]);
  static String? get storeAddress => _firstNonEmpty([currentUser?['address']]);
  static String? get storePhone =>
      _firstNonEmpty([currentUser?['phone_number']]);

  static String? _firstNonEmpty(List<Object?> values) {
    for (final value in values) {
      final text = value?.toString().trim();
      if (text != null && text.isNotEmpty) return text;
    }
    return null;
  }

  static Future<void> setPartnerStoreInfo({
    required String adminUserId,
    required String storeId,
    required String userType,
  }) async {
    await setUser({
      'partnerAdminUserId': adminUserId,
      'partnerStoreId': storeId,
      'partnerUserType': userType,
    });
  }

  /// Local-only copy of a submitted FPO/Agro registration form, kept so
  /// the pending-review page can redisplay what was submitted and so it's
  /// ready to send once a real submission endpoint exists (see TODO in
  /// fpo_registration_dialog.dart). Never synced to any backend today.
  static Map<String, dynamic>? get fpoRegistrationDraft =>
      (currentUser?['fpoRegistrationDraft'] as Map?)?.cast<String, dynamic>();

  static Future<void> setFpoRegistrationDraft(Map<String, dynamic> data) =>
      setUser({'fpoRegistrationDraft': data});

  /// Clears the session and every local cache (SharedPreferences, Hive
  /// listing caches, network image cache) so nothing from this user's
  /// session lingers for whoever logs in next on this device.
  /// Note: No API call to invalidate server session.
  static Future<void> logout() async {
    currentUser = null; // Clear memory

    // Clear all SharedPreferences except device-level settings like locale.
    final prefs = await SharedPreferences.getInstance();
    final preserved = <String, Object?>{
      for (final key in _prefsKeysToPreserve)
        if (prefs.containsKey(key)) key: prefs.get(key),
    };
    await prefs.clear();
    for (final entry in preserved.entries) {
      final value = entry.value;
      if (value is String) await prefs.setString(entry.key, value);
      if (value is bool) await prefs.setBool(entry.key, value);
      if (value is int) await prefs.setInt(entry.key, value);
      if (value is double) await prefs.setDouble(entry.key, value);
      if (value is List<String>) await prefs.setStringList(entry.key, value);
    }

    // Clear cached listing data (Hive) — safe even if a box was never
    // opened this session.
    for (final boxName in _hiveBoxesToClear) {
      try {
        await Hive.deleteBoxFromDisk(boxName);
      } catch (_) {
        // Box didn't exist / couldn't be opened — nothing to clear.
      }
    }

    // Clear cached network images (product photos, avatars, etc.).
    try {
      await DefaultCacheManager().emptyCache();
    } catch (_) {}
  }
}
