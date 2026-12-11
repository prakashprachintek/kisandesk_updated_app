import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:mainproject1/views/notification module/ringtone_service.dart';
import 'notification_data.dart';
import '../../main.dart';
import './request_popup.dart';
import 'fertilizer_order_popup.dart';
import 'package:get/get.dart';
import '../home/HomePage.dart';
import '../machinery/orderTransactionTab.dart';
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
    if (kDebugMode) debugPrint('Push data for popup: ${jsonEncode(data)}');
    // Fertilizer orders get their order-details popup, not accept/ignore.
    if (FertilizerOrderPush.matches(data)) {
      _showFertilizerOrder(data);
      return;
    }
    final reqId = NotificationData.fromMap(data).reqId;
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

  /// The device's FCM token, for `verify_otp`. Retries a few times (the
  /// first call after install can fail while Play services registers the
  /// app) and never throws, so login still works if no token is available.
  static Future<String?> getFcmToken() async {
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final token =
            await _messaging.getToken().timeout(const Duration(seconds: 10));
        if (token != null && token.isNotEmpty) {
          debugPrint('FCM token ready (${token.length} chars)');
          return token;
        }
      } catch (e) {
        debugPrint('FCM token attempt $attempt failed: $e');
      }
      if (attempt < 3) {
        await Future.delayed(Duration(seconds: attempt));
      }
    }
    return null;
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

    // Warm up the token in the background. main() awaits initialize()
    // before drawing the first screen, and with no network the retries can
    // take ~30s, so this must not be awaited. getFcmToken never throws, and
    // verify_otp fetches the token itself at login.
    unawaited(getFcmToken());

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
      final data = message.data;

      // Fertilizer orders: no ringing, just the order details.
      if (_isFertilizerOrder(message)) {
        _showFertilizerOrder(data,
            title: message.notification?.title,
            body: message.notification?.body);
        _showLocalNotification(message, silent: true);
        return;
      }

      // App is open: ring with the phone's default ringtone ourselves and
      // post the tray entry on the silent channel, so it isn't heard twice.
      if (isOrderUpdate(data)) {
        // e.g. the farmer's "operator accepted your order" — no
        // accept/ignore popup, just ring briefly.
        RingtoneService.ringOnce();
      } else {
        RingtoneService.start();
        Future.delayed(const Duration(milliseconds: 300), () {
          final context = MyApp.navigatorKey.currentContext;
          if (context != null) {
            showRequestPopup(context, data);
          }
        });
      }

      _showLocalNotification(message, silent: true);
    });

    // ======================
    // BACKGROUND CLICK
    // ======================
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _handleNotificationTap(message);
    });

    // ======================
    // KILLED STATE
    // ======================
    RemoteMessage? initialMessage = await _messaging.getInitialMessage();

    if (initialMessage != null) {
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
    }
  }

  // ======================
  // LOCAL NOTIFICATION INIT
  // ======================
  /// Rings with the phone's default ringtone. Also the manifest's
  /// `default_notification_channel_id`, so pushes Android displays itself
  /// (app closed, payload with a `notification` block) ring the same way.
  static const String ringChannelId = 'booking_ringtone_channel';

  /// Same notifications while the app is open — RingtoneService plays the
  /// sound then, so the tray entry itself stays quiet.
  static const String silentChannelId = 'booking_silent_channel';

  /// Older channel that played the bundled alert.mp3. Android never lets
  /// an app change a channel's sound after creation, hence new channels.
  static const String _legacyChannelId = 'request_channel';

  /// Fertilizer order pushes: shown, never rung. For pushes Android shows
  /// itself (app closed, payload with a `notification` block) the backend
  /// should set `android.notification.channel_id` to this, otherwise they
  /// land on the default ring channel.
  static const String fertilizerChannelId = 'fertilizer_orders_channel';

  static bool _isFertilizerOrder(RemoteMessage m) =>
      FertilizerOrderPush.matches(m.data,
          title: m.notification?.title, body: m.notification?.body);

  static void _showFertilizerOrder(Map<String, dynamic> data,
      {String? title, String? body}) {
    int retries = 0;
    void tryShow() {
      final context = MyApp.navigatorKey.currentContext;
      if (context != null) {
        showDialog(
          context: context,
          builder: (_) => FertilizerOrderPopup(
            order: FertilizerOrderPush.fromData(data, title: title, body: body),
          ),
        );
      } else if (retries++ < 5) {
        Future.delayed(const Duration(milliseconds: 300), tryShow);
      }
    }

    tryShow();
  }

  static Future<void> initializeLocalNotifications() async {
    final android = _localNotifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await android?.deleteNotificationChannel(_legacyChannelId);
    await android?.createNotificationChannel(const AndroidNotificationChannel(
      ringChannelId,
      'Machine bookings',
      description: 'New booking requests and order updates',
      importance: Importance.max,
      playSound: true,
      sound: UriAndroidNotificationSound('content://settings/system/ringtone'),
      audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
    ));
    await android?.createNotificationChannel(const AndroidNotificationChannel(
      fertilizerChannelId,
      'Fertilizer orders',
      description: 'Agri Inputs order updates',
      importance: Importance.high,
      playSound: false,
      enableVibration: false,
    ));
    await android?.createNotificationChannel(const AndroidNotificationChannel(
      silentChannelId,
      'Machine bookings (in app)',
      description: 'Shown while the app is open',
      importance: Importance.high,
      playSound: false,
    ));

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
  /// Whether a push is an update on the user's own order (e.g. the
  /// operator accepted it) rather than a new booking request to act on.
  /// The backend should send `type: "order_accepted"` (or another
  /// `order_*` type) for these; `status: accepted/confirmed` is also
  /// recognised.
  static bool isOrderUpdate(Map<String, dynamic> data) {
    if (FertilizerOrderPush.matches(data)) return false;
    final type = (data['type'] ?? '').toString().trim().toLowerCase();
    if (type.startsWith('order_')) return true;
    if (type.isNotEmpty) return false;
    final status = (data['status'] ?? '').toString().trim().toLowerCase();
    return status == 'accepted' || status == 'confirmed';
  }

  static Future<void> _showLocalNotification(RemoteMessage message,
      {bool silent = false}) async {
    if (_isFertilizerOrder(message)) {
      final order = FertilizerOrderPush.fromData(message.data,
          title: message.notification?.title,
          body: message.notification?.body);
      await _localNotifications.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        order.title.isNotEmpty
            ? order.title
            : (order.isUpdate ? 'Order update' : 'New fertilizer order'),
        [
          if (order.orderId.isNotEmpty) order.orderId,
          order.summary,
        ].where((e) => e.isNotEmpty).join(' · '),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            fertilizerChannelId,
            'Fertilizer orders',
            importance: Importance.high,
            priority: Priority.high,
            playSound: false,
            enableVibration: false,
            category: AndroidNotificationCategory.status,
          ),
        ),
        payload: jsonEncode(message.data),
      );
      return;
    }
    final isUpdate = isOrderUpdate(message.data);
    final androidDetails = AndroidNotificationDetails(
      silent ? silentChannelId : ringChannelId,
      silent ? 'Machine bookings (in app)' : 'Machine bookings',
      importance: Importance.max,
      priority: Priority.high,
      // A new request is time-sensitive (the operator is expected to
      // accept/ignore promptly), so treat it like an incoming call: wake
      // a locked screen and keep ringing until it's opened (FLAG_INSISTENT).
      fullScreenIntent: !isUpdate,
      category: isUpdate
          ? AndroidNotificationCategory.status
          : AndroidNotificationCategory.call,
      additionalFlags:
          (!isUpdate && !silent) ? Int32List.fromList(const [4]) : null,
      timeoutAfter: (!isUpdate && !silent) ? 45000 : null,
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
      message.data['title']?.toString(),
      if (!isUpdate && requestInfo.farmerName.isNotEmpty)
        'New request from ${requestInfo.farmerName}',
    ]) ??
        (isUpdate ? 'Your machine order was accepted' : 'New Machine Request');

    final body = _firstNonEmpty([
      message.notification?.body,
      workDetails.isNotEmpty ? workDetails : null,
      message.data['body']?.toString(),
    ]) ??
        '';

    await _localNotifications.show(
      // Notification ids are 32-bit ints.
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      NotificationDetails(android: androidDetails),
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
    _navigate(message.data);
  }

  static void _navigate(Map<String, dynamic> data) {
    RingtoneService.stop();
    Get.offAll(() => HomePage());

    if (FertilizerOrderPush.matches(data)) {
      Future.delayed(const Duration(milliseconds: 500),
          () => _showFertilizerOrder(data));
      return;
    }

    // Order updates open the farmer's own bookings; new requests show the
    // accept/ignore popup.
    if (isOrderUpdate(data)) {
      Future.delayed(const Duration(milliseconds: 500), () {
        Get.to(() => const Ordertransactiontab());
      });
      return;
    }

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

}