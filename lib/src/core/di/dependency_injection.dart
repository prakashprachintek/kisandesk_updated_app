import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import 'package:mainproject1/src/features/auth/repository/auth_repository.dart';
import 'package:mainproject1/src/features/auth/view_model/login_controller.dart';
import 'package:mainproject1/src/features/reels/data/reel_repository.dart';
import 'package:mainproject1/src/features/reels/view_model/reels_controller.dart';
import '../network/api_client.dart';

class DependencyInjection {
  static Future<void> init() async {
    // Network client
    Get.lazyPut(() => ApiClient());

    // Repository layer
    Get.lazyPut(() => AuthRepository(Get.find<ApiClient>()));

    // ViewModel layer
    Get.lazyPut(() => LoginController(Get.find<AuthRepository>()));

    // Reels feature. lazyPut only registers a *factory* — the
    // FirebaseFirestore.instance call inside it doesn't actually run until
    // something first calls Get.find<ReelsController>(), which happens
    // later (when a screen needs it), well after Firebase.initializeApp()
    // in main(). Do not switch this to Get.put/eager construction here —
    // DependencyInjection.init() runs before Firebase.initializeApp().
    Get.lazyPut(() => ReelRepository(FirebaseFirestore.instance));
    Get.lazyPut(() => ReelsController(Get.find<ReelRepository>()));
  }
}
