import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:mainproject1/views/notification module/ringtone_service.dart';
import 'notification_data.dart';
import '../../main.dart';
import './request_popup.dart';
import 'package:get/get.dart';
import '../home/HomePage.dart';
import '../services/api_config.dart';
import '../services/user_session.dart';

class PushNotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  // Tracks the request currently shown in a RequestPopup, if any. FCM can
  // (and does) sometimes deliver the same message more than once, and the
  // foreground listener + notification-tap handler can also both fire for
  // the same message — without this guard that stacks two identical
  // popups on top of each other, so dismissing the first one just reveals
  // a second, making it look like "Ignore didn't work" on the first tap.
  static String? _activeRequestId;

  /// Shows the accept/ignore popup for a machinery request, skipping it if
  /// one for the same request is already on screen.
  static void showRequestPopup(BuildContext context, Map<String, dynamic> data) {
    final reqId = data['reqId']?.toString();
    if (reqId != null && reqId.isNotEmpty && reqId == _activeRequestId) {
      return;
    }
    _activeRequestId = reqId;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => RequestPopup(
        notificationData: NotificationData.fromMap(data),
      ),
    ).then((_) {
      if (_activeRequestId == reqId) _activeRequestId = null;
    });
  }

  // 🔥 store notification for killed state
  static Map<String, dynamic>? pendingNotificationData;

  // ======================
  // INIT
  // ======================
  static Future<void> initialize() async {
    NotificationSettings settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    print("🔔 Permission: ${settings.authorizationStatus}");

    String? token = await _messaging.getToken();
    print("🔥 FCM TOKEN: $token");

    // FCM tokens can rotate after login (app reinstall, data clear, token
    // expiry) — the backend only ever learns the token sent once at
    // verify_otp, so a rotated token silently breaks delivery for that
    // device until the next login. Push any refreshed token back so the
    // backend stays in sync.
    FirebaseMessaging.instance.onTokenRefresh.listen(_syncTokenWithBackend);

    // ======================
    // FOREGROUND
    // ======================
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print("📩 FOREGROUND MESSAGE");

      RingtoneService.start();

      final data = message.data;

      Future.delayed(const Duration(milliseconds: 300), () {
        final context = MyApp.navigatorKey.currentContext;

        if (context != null) {
          showRequestPopup(context, data);
        }
      });

      _showLocalNotification(message);
    });

    // ======================
    // BACKGROUND CLICK
    // ======================
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      print("📩 CLICKED (background)");
      _handleNotificationTap(message);
    });

    // ======================
    // KILLED STATE
    // ======================
    RemoteMessage? initialMessage = await _messaging.getInitialMessage();

    if (initialMessage != null) {
      print("📩 CLICKED (killed)");
      pendingNotificationData = initialMessage.data;
    }
  }

  // ======================
  // TOKEN REFRESH SYNC
  // ======================
  // Reuses the existing generic user-update endpoint (the same one profile
  // edits go through) rather than a dedicated token endpoint, since none
  // exists in this codebase. Sends "token" under the same field name the
  // backend already accepts at verify_otp — if the backend expects a
  // different field name for updates, adjust this to match.
  static Future<void> _syncTokenWithBackend(String token) async {
    final userId = UserSession.user?["_id"];
    if (userId == null) return;

    try {
      await http.post(
        Uri.parse("${KD.api}/user/update_user"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"_id": userId, "token": token}),
      );
    } catch (e) {
      debugPrint("Failed to sync refreshed FCM token: $e");
    }
  }

  // ======================
  // LOCAL NOTIFICATION INIT
  // ======================
  static Future<void> initializeLocalNotifications() async {
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'request_channel',
      'Request Notifications',
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('alert'),
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    await _localNotifications.initialize(
      const InitializationSettings(android: androidSettings),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload != null) {
          final data = jsonDecode(response.payload!);
          _navigate(data);
        }
      },
    );
  }

  // ======================
  // SHOW LOCAL NOTIFICATION
  // ======================
  static Future<void> _showLocalNotification(RemoteMessage message) async {
    const androidDetails = AndroidNotificationDetails(
      'request_channel',
      'Request Notifications',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('alert'),
      // A machine request is time-sensitive (the owner is expected to
      // accept/ignore promptly), so treat it like an incoming call: wake
      // a locked screen instead of just posting a silent tray icon, and
      // show full content on the lock screen rather than a redacted one.
      fullScreenIntent: true,
      category: AndroidNotificationCategory.call,
      visibility: NotificationVisibility.public,
    );

    // The backend's push payload doesn't reliably include a generic
    // `notification`/`title`+`body` block, which left the lock-screen
    // notification blank-looking even though the same request details
    // display fine once the app is opened (the in-app popup parses them
    // from these exact `data` fields via NotificationData). Build the
    // same informative text here so the request is actually readable
    // from the lock screen — this deliberately avoids easy_localization
    // (`tr()`), since this can run in a background isolate with no
    // active Flutter app/locale to read from.
    final requestInfo = NotificationData.fromMap(message.data);
    final workDetails = [requestInfo.machineryType, requestInfo.workType]
        .where((s) => s.isNotEmpty)
        .join(' • ');

    final title = _firstNonEmpty([
      message.notification?.title,
      requestInfo.farmerName.isNotEmpty
          ? 'New request from ${requestInfo.farmerName}'
          : null,
      message.data['title']?.toString(),
    ]) ??
        'New Machine Request';

    final body = _firstNonEmpty([
      message.notification?.body,
      workDetails.isNotEmpty ? workDetails : null,
      message.data['body']?.toString(),
    ]) ??
        '';

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch,
      title,
      body,
      const NotificationDetails(android: androidDetails),
      payload: jsonEncode(message.data),
    );
  }

  static String? _firstNonEmpty(List<String?> values) {
    for (final v in values) {
      if (v != null && v.trim().isNotEmpty) return v;
    }
    return null;
  }

  // ======================
  // HANDLE TAP
  // ======================
  static void _handleNotificationTap(RemoteMessage message) {
    final data = message.data;

    Get.offAll(() => HomePage());

    Future.delayed(const Duration(milliseconds: 500), () {
      _showPopupWhenReady(data);
    });
  }

  static void _navigate(Map<String, dynamic> data) {
    Get.offAll(() => HomePage());

    Future.delayed(const Duration(milliseconds: 500), () {
      _showPopupWhenReady(data);
    });
  }

  // ======================
  // SAFE POPUP
  // ======================
  static void _showPopupWhenReady(Map<String, dynamic> data) {
    int retries = 0;

    void tryShow() {
      final context = MyApp.navigatorKey.currentContext;

      if (context != null) {
        showRequestPopup(context, data);
      } else if (retries < 5) {
        retries++;
        Future.delayed(const Duration(milliseconds: 300), tryShow);
      }
    }

    tryShow();
  }
}

// ======================
// BACKGROUND HANDLER
// ======================
// Required so the AOT compiler keeps this reachable as a background-isolate
// entry point in release builds — without it, FirebaseMessaging.onBackgroundMessage
// can silently fail to fire on a real device even though it works fine in
// debug, which is exactly the "no notification when the app is closed" bug.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await PushNotificationService.initializeLocalNotifications();

  // When the backend's push includes a `notification` block, Android's
  // FCM SDK auto-displays its own system notification for it whenever the
  // app isn't in the foreground — that happens at the OS level and can't
  // be prevented from Dart. Also showing our own richer one on top of
  // that is what produced two notifications for the same request. Only
  // show ours when the payload is data-only, so there's ever just one.
  //
  // The trade-off: until the backend sends this push as data-only (no
  // top-level `notification` field, everything under `data`), the
  // preview shown while swiping down the shade will be the OS's plain
  // one rather than our farmer-name/machine-details version — tapping it
  // still opens the app with full details either way.
  if (message.notification == null) {
    await PushNotificationService._showLocalNotification(message);
  }

  print("📩 BACKGROUND MESSAGE: ${message.data}");
}