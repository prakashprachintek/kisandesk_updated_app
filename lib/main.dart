import 'dart:io';
import 'dart:ui';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:get/get_navigation/src/root/get_material_app.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mainproject1/firebase_options.dart';
import 'package:mainproject1/src/core/di/dependency_injection.dart';
import 'package:mainproject1/src/core/routes/app_routes.dart';
import 'package:mainproject1/src/shared/presentation/widgets/connectivity_banner.dart';

import 'views/other/welcome.dart';
import 'views/home/HomePage.dart';
import 'src/shared/presentation/widgets/role_switch.dart';
import 'views/services/user_session.dart';
import 'views/notification module/push_notification_service.dart';
import 'views/services/version_control_service.dart';
import 'views/services/dev_http_overrides.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Dev/test server (13.233.81.148) uses a TLS cert that's expired and
  // issued for a different hostname — trust it in debug builds only.
  if (kDebugMode) {
    HttpOverrides.global = DevHttpOverrides();
  }

  // Load stored user session before app starts
  await UserSession.loadUserFromPrefs();
  await DependencyInjection.init(); // Initialize DI
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // Pass all uncaught Flutter errors to Crashlytics
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;

  // For async errors outside Flutter framework
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
  await EasyLocalization.ensureInitialized();

  // Set Firebase background message handler (push received when app is killed/background)
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // Initialize Local Notifications (for showing in foreground & tap handling)
  await PushNotificationService.initializeLocalNotifications();

  // Initialize Push Notification Service (handles foreground, background, killed taps)
  await PushNotificationService.initialize();

  // Run App
  runApp(
    EasyLocalization(
      supportedLocales: [
        Locale('en'),
        Locale('kn'),
        Locale('hi'),
        Locale('mr'),
      ],
      path: 'assets/lang',
      fallbackLocale: Locale('en'),
      // First launch starts in English instead of the phone's language;
      // a language the user picks is saved and used from then on.
      startLocale: Locale('en'),
      child: MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  // Global navigator key to allow navigation from notification handlers
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    // Wait until the Navigator overlay is ready, then check version
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // ---- robust wait for overlay ----
      while (MyApp.navigatorKey.currentState?.overlay == null) {
        await Future.delayed(const Duration(milliseconds: 50));
      }
      // ---------------------------------
      VersionControlService.checkAppVersion();
    });
  }

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      // NOTE: deliberately no `key: ValueKey(locale)` here. That was tried
      // as a way to force every already-built screen to pick up a new
      // locale immediately, but keying the whole GetMaterialApp forces
      // Flutter to tear down and recreate its Navigator (and the
      // GlobalKey — MyApp.navigatorKey — bound to it) on every single
      // switch. GetX keeps its own internal routing/observer state tied
      // to that Navigator, and repeatedly destroying + recreating it left
      // that state increasingly inconsistent, so language switching would
      // stop working after toggling back and forth a few times. The
      // Navigator here now stays a single stable instance for the app's
      // whole lifetime; screens instead force their own refresh by
      // resetting navigation to a fresh instance of themselves right
      // after calling context.setLocale() (see HomePage's language
      // dropdown and RoleSwitch for the pattern) — same end result
      // (fresh tr() calls everywhere), without repeatedly tearing down
      // the app's core navigation plumbing.
      title: 'Kisan Desk'.tr(),
      debugShowCheckedModeBanner: false,
      theme: _buildThemeData(),
      navigatorKey:
          MyApp.navigatorKey, // Optional, GetX manages this internally
      supportedLocales: context.supportedLocales,
      localizationsDelegates: context.localizationDelegates,
      locale: EasyLocalization.of(context)!.locale,
      // Wraps every screen with a "no internet connection" banner, so
      // individual screens don't each need their own connectivity check.
      // Cap very large system font sizes: past ~1.3x, fixed-height cards
      // and app bars across the app overflow ("BOTTOM OVERFLOWED BY ...").
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: ConnectivityBanner(child: child ?? const SizedBox.shrink()),
      ),
      // 👇 GetX handles routes and navigation
      // HomePage (with its usual app bar, bottom nav, drawer, and banner)
      // is always the landing page. Role/category only changes what's
      // reachable from there — e.g. HomePage's Partner tile (see
      // _buildCategoriesGrid) and, once in Partner mode, which dashboard
      // resolvePartnerDestination sends the user to.
      home: UserSession.user != null
          ? (UserSession.isPartnerMode
              ? resolvePartnerDestination()
              : HomePage())
          : KisanDeskScreen(),

      // Optional named route setup if needed
      getPages: AppRoutes.routes,
    );
  }

  /// Kannada, Hindi and Marathi aren't in DMSans, so they're drawn with a
  /// system fallback font whose natural line height is far taller than
  /// DMSans'. Every line in those languages then took more vertical space
  /// than layouts were built for, overflowing fixed-height cards, chips and
  /// headers. Pinning the line height (with even leading) makes a line the
  /// same height in every language.
  static TextTheme _withScriptSafeLineHeight(TextTheme t) {
    TextStyle? fix(TextStyle? s) => s?.copyWith(
          height: 1.35,
          leadingDistribution: TextLeadingDistribution.even,
        );
    return t.copyWith(
      displayLarge: fix(t.displayLarge),
      displayMedium: fix(t.displayMedium),
      displaySmall: fix(t.displaySmall),
      headlineLarge: fix(t.headlineLarge),
      headlineMedium: fix(t.headlineMedium),
      headlineSmall: fix(t.headlineSmall),
      titleLarge: fix(t.titleLarge),
      titleMedium: fix(t.titleMedium),
      titleSmall: fix(t.titleSmall),
      bodyLarge: fix(t.bodyLarge),
      bodyMedium: fix(t.bodyMedium),
      bodySmall: fix(t.bodySmall),
      labelLarge: fix(t.labelLarge),
      labelMedium: fix(t.labelMedium),
      labelSmall: fix(t.labelSmall),
    );
  }

  ThemeData _buildThemeData() {
    return ThemeData(
      primaryColor: Color(0xFF1B5E20),
      colorScheme: ColorScheme.fromSwatch(primarySwatch: Colors.teal)
          .copyWith(secondary: Color(0xFFFFA000)),
      scaffoldBackgroundColor: Colors.white,
      textTheme: _withScriptSafeLineHeight(
        GoogleFonts.dmSansTextTheme(Theme.of(context).textTheme),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Color.fromARGB(255, 29, 108, 92), //appbar color
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: Color.fromARGB(255, 29, 108, 92),
          minimumSize: Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Color(0xFF1B5E20), width: 2),
        ),
        labelStyle: TextStyle(color: Colors.grey[700]),
      ),
      fontFamily: 'DMSans',
    );
  }
}
