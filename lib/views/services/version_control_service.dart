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
import '../../src/shared/presentation/widgets/app_message_dialog.dart';

class VersionControlService {
  // -----------------------------------------------------------------
  // API
  // -----------------------------------------------------------------
  static const String _versionControlUrl = "${KD.api}/app/get_master_data";

  // -----------------------------------------------------------------
  // Public entry point – no BuildContext needed
  
  // -----------------------------------------------------------------
  static Future<void> checkAppVersion() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;
      debugPrint('Current app version: $currentVersion');

      final response = await http.post(
        Uri.parse(_versionControlUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'type': 'versionControl'}),
      );

      if (response.statusCode != 200) {
        _showSnackBar(
            "${tr('Failed_to_fetch_version_info')}: ${response.statusCode}");
        return;
      }

      final data = jsonDecode(response.body);

      if (data['status'] != 'success' ||
          data['results'] is! List ||
          data['results'].isEmpty) {
        _showSnackBar(tr('Invalid_API_response_structure'));
        return;
      }

      final firstResult = data['results'][0]; 

      // Version info (inside the "version" object)
      final versionData = firstResult['version'] as Map<String, dynamic>;

      final latestVersion        = versionData['latest_version']?.toString()        ?? '1.0.0';
      final minSupportedVersion  = versionData['min_supported_version']?.toString() ?? '1.0.0';


      final String? supportMobileNumber   = firstResult['supportMobileNumber']?.toString();
      final String? supportWhatsAppNumber = firstResult['supportWhatsAppNumber']?.toString();


      final pref = await SharedPreferences.getInstance();
      await pref.setString(LocalDBConstant.supportMobileNumber.key,   supportMobileNumber   ?? '');
      await pref.setString(LocalDBConstant.supportWhatsAppNumber.key, supportWhatsAppNumber ?? '');

      debugPrint('API response - Latest: $latestVersion, Min Supported: $minSupportedVersion');

      if (_isVersionLower(currentVersion, minSupportedVersion)) {
        debugPrint('Triggering force update dialog');
        _showForceUpdateDialog(latestVersion);
      } else if (_isVersionLower(currentVersion, latestVersion)) {
        debugPrint('Triggering optional update dialog');
        _showOptionalUpdateDialog(latestVersion);
      } else {
        debugPrint('No update required');
      }
    } catch (e) {
      debugPrint('Error checking app version: $e');
      _showSnackBar(tr('Network_error_while_checking_version'));
    }
  }

  // -----------------------------------------------------------------
  // Helper: version comparison
  // -----------------------------------------------------------------
  static bool _isVersionLower(String current, String required) {
    final cur = current.split('.').map(int.parse).toList();
    final req = required.split('.').map(int.parse).toList();

    for (int i = 0; i < cur.length && i < req.length; i++) {
      if (cur[i] < req[i]) return true;
      if (cur[i] > req[i]) return false;
    }
    return false; // equal or current has extra segments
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
  // Helper: SnackBar (also uses navigatorKey)
  // -----------------------------------------------------------------
  static void _showSnackBar(String message) {
    final ctx = MyApp.navigatorKey.currentState?.overlay?.context;
    if (ctx == null) return;
    showAppMessageDialog(ctx, message: message, isError: true);
  }

  // -----------------------------------------------------------------
  // TODO: Open Play Store / App Store
  // -----------------------------------------------------------------
  static void _launchStore() {
    // Example with url_launcher:
    // final uri = Uri.parse(
    //   Platform.isAndroid
    //       ? 'https://play.google.com/store/apps/details?id=com.your.package'
    //       : 'https://apps.apple.com/app/idYOUR_APP_ID');
    // launchUrl(uri);
  }
}
