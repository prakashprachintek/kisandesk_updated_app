// lib/services/version_control_service.dart
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mainproject1/src/core/constant/local_db_constant.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../main.dart';
import 'api_config.dart';
import 'package:url_launcher/url_launcher.dart';

class VersionControlService {
  // -----------------------------------------------------------------
  // API
  // -----------------------------------------------------------------
  static const String _versionControlUrl = "${KD.api}/app/get_master_data";

  // -----------------------------------------------------------------
  // Public entry point – no BuildContext needed
  
  // -----------------------------------------------------------------
  /// Runs silently in the background on launch. Users only ever see the
  /// update dialogs: a missing/odd versionControl record or a network
  /// problem is logged, never shown (it used to pop "Invalid API response
  /// structure" on every launch when production had no such record).
  static Future<void> checkAppVersion() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;

      final response = await http
          .post(
            Uri.parse(_versionControlUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'type': 'versionControl'}),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        debugPrint('Version check: HTTP ${response.statusCode}');
        return;
      }

      final data = jsonDecode(response.body);
      final results = data is Map ? data['results'] : null;
      if (data is! Map ||
          data['status'] != 'success' ||
          results is! List ||
          results.isEmpty ||
          results.first is! Map) {
        debugPrint('Version check: no versionControl record');
        return;
      }

      final firstResult = results.first as Map;
      final versionData =
          firstResult['version'] is Map ? firstResult['version'] as Map : const {};

      final latestVersion =
          versionData['latest_version']?.toString() ?? currentVersion;
      final minSupportedVersion =
          versionData['min_supported_version']?.toString() ?? '0.0.0';

      final pref = await SharedPreferences.getInstance();
      await pref.setString(LocalDBConstant.supportMobileNumber.key,
          firstResult['supportMobileNumber']?.toString() ?? '');
      await pref.setString(LocalDBConstant.supportWhatsAppNumber.key,
          firstResult['supportWhatsAppNumber']?.toString() ?? '');

      if (_isVersionLower(currentVersion, minSupportedVersion)) {
        _showForceUpdateDialog(latestVersion);
      } else if (_isVersionLower(currentVersion, latestVersion)) {
        _showOptionalUpdateDialog(latestVersion);
      }
    } catch (e) {
      debugPrint('Version check failed: $e');
    }
  }

  // -----------------------------------------------------------------
  // Helper: version comparison ("1.0.2", tolerates "1.0.2+13" / junk)
  // -----------------------------------------------------------------
  static List<int> _parts(String v) => v
      .split('+')
      .first
      .split('.')
      .map((p) => int.tryParse(p.trim()) ?? 0)
      .toList();

  static bool _isVersionLower(String current, String required) {
    final cur = _parts(current);
    final req = _parts(required);
    for (int i = 0; i < cur.length || i < req.length; i++) {
      final c = i < cur.length ? cur[i] : 0;
      final r = i < req.length ? req[i] : 0;
      if (c < r) return true;
      if (c > r) return false;
    }
    return false;
  }

  // -----------------------------------------------------------------
  // Dialogs – use the global navigator key
  // -----------------------------------------------------------------
  static void _showForceUpdateDialog(String latestVersion) {
    final ctx = MyApp.navigatorKey.currentState?.overlay?.context;
    if (ctx == null) return;

    showDialog(
      context: ctx,
      barrierDismissible: false,
      builder: (_) => WillPopScope(
        onWillPop: () async => false, // extra safety for Android back button
        child: AlertDialog(
          title: Text('Update_Required'.tr()),
          content: Text(
              "${tr('Your_app_version_is_outdated_Please_update_to_version')} $latestVersion ${tr('to_continue_using_the_app')}."),
          actions: [
            TextButton(
              onPressed: _launchStore,
              child: Text('Update_Now'.tr(),
                  style: TextStyle(
                      color: Color.fromARGB(255, 29, 108, 92),
                      fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  static void _showOptionalUpdateDialog(String latestVersion) {
    final ctx = MyApp.navigatorKey.currentState?.overlay?.context;
    if (ctx == null) return;

    showDialog(
      context: ctx,
      barrierDismissible: true,
      builder: (_) => AlertDialog(
        title: Text('New_Version_Available'.tr()),
        content: Text(
            "${tr('A_new_version')} ($latestVersion) ${tr('is_available_Would_you_like_to_update_now')}"),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Later'.tr(),
                style: TextStyle(
                    color: Color.fromARGB(255, 29, 108, 92),
                    fontWeight: FontWeight.bold)),
          ),
          TextButton(
            onPressed: () {
              _launchStore();
              Navigator.of(ctx).pop();
            },
            child: Text('Update_Now'.tr(),
                style: TextStyle(
                    color: Color.fromARGB(255, 29, 108, 92),
                    fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // -----------------------------------------------------------------
  // Open the app's Play Store page
  // -----------------------------------------------------------------
  static Future<void> _launchStore() async {
    final market =
        Uri.parse('market://details?id=com.prachintek.kisandesk');
    final web = Uri.parse(
        'https://play.google.com/store/apps/details?id=com.prachintek.kisandesk');
    try {
      if (await launchUrl(market, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {}
    await launchUrl(web, mode: LaunchMode.externalApplication);
  }
}
