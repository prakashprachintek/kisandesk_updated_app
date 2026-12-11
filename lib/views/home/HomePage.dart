import 'dart:convert';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mainproject1/src/shared/presentation/widgets/app_message_dialog.dart';
import 'package:mainproject1/src/shared/presentation/widgets/blank_avatar.dart';
import 'package:mainproject1/src/shared/presentation/widgets/role_switch.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:mainproject1/src/features/reels/view_model/reels_controller.dart';
import 'package:mainproject1/src/shared/presentation/widgets/reel_widgets.dart';
import 'package:easy_localization/easy_localization.dart';
// Location packages
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart' as geocod;
import 'package:mainproject1/src/core/constant/api_constants.dart';
import 'package:mainproject1/src/shared/presentation/widgets/flutter_inappwebview.dart';
import 'package:mainproject1/views/home/app_settings.dart';
import '../home/listmymachines.dart';
import '../machinery/machine_owner_operators_page.dart';
import '../machinery/machine_owner_stats_page.dart';
import '../machinery/machine_request_orders_page.dart';
import '../machinery/machine_credit_page.dart';
import '../machinery/orderTransactionTab.dart';
import '../partner/fpo_inventory_dashboard.dart';
import '../partner/fpo_sales_dashboard.dart';
import '../partner/fpo_credit_dashboard.dart';
import '../partner/dealer_products_pages.dart';
import '../partner/partner_ledger_page.dart';
import '../partner/partner_main_dashboard_page.dart';
import '../partner/partner_orders_page.dart';
import '../partner/store_users_page.dart';
import '../partner/store_expenditure_page.dart';
import '../fertilizers/fertilizer_delivery_requests_screen.dart';
import 'package:mainproject1/views/notification%20module/allNotification.dart';
import '../fertilizers/fertilizer_list_screen.dart';
import '../schemes/govt_schemes_page.dart';
import '../reels/reels_page.dart';
import '../reels/reels_listing_page.dart';
import '../other/add_page.dart';
import 'package:mainproject1/views/marketplace/Market_page.dart';
// Adjust these imports for your actual file structure

import 'package:http/http.dart' as http;
import '../other/welcome.dart';
import '../profile/personalDetailsPage.dart';

import '../mandi/mandiRates.dart';
import '../services/api_config.dart';
import '../services/support_page.dart';
import '../services/user_session.dart';
import '../services/role_menu_service.dart';

import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../mandi/mandiService.dart';
import '../machinery/machinery_rent_page.dart';
import 'package:get/get.dart' hide Trans;
import '../notification module/push_notification_service.dart';

/// One entry in the home category grid — an image asset, a network image,
/// or a Material icon (used for categories without a dedicated image
/// asset). [onTap] is optional: when null, _buildCategoriesGrid falls back
/// to the legacy index-based _handleCategoryTap (the farmer tile set);
/// the Partner-category tile sets (Dealer/Retailer/Delivery/Machine
/// partner) each supply their own so tapping doesn't depend on position.
/// Muted accent colours for the home tiles — one per tile, so tiles are
/// easy to tell apart without the screen looking busy.
class _TileColors {
  static const brand = Color(0xFF1D6C5C);
  static const blue = Color(0xFF2563EB);
  static const indigo = Color(0xFF4F46E5);
  static const amber = Color(0xFFB45309);
  static const green = Color(0xFF15803D);
  static const purple = Color(0xFF7C3AED);
  static const rose = Color(0xFFBE123C);
  static const cyan = Color(0xFF0E7490);
}

/// One tile in the home grid: a Material icon, its accent colour, and a
/// label. [onTap] is optional: when null, _buildCategoriesGrid falls back
/// to the legacy index-based _handleCategoryTap (the farmer tile set);
/// the Partner-category tile sets (Dealer/Retailer/Delivery/Machine
/// partner) each supply their own so tapping doesn't depend on position.
class _CategoryDef {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback? onTap;

  /// Optional artwork (assets/dashboard/tile_*.png) shown instead of the
  /// tinted icon badge.
  final String? image;

  /// Full-bleed photo used by the original tile design, which is still
  /// shown to user_category "Farmer" accounts (see _PhotoCategoryCard).
  final String? photo;

  const _CategoryDef({
    required this.icon,
    required this.label,
    this.color = _TileColors.brand,
    this.onTap,
    this.image,
    this.photo,
  });
}

/// The original home tile: a photo on top of a white-to-green gradient card
/// with a centred bold label. Used only for user_category "Farmer".
class _PhotoCategoryCard extends StatelessWidget {
  final String image;
  final String label;
  final VoidCallback onTap;

  const _PhotoCategoryCard({
    Key? key,
    required this.image,
    required this.label,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          gradient:
              const LinearGradient(colors: [Colors.white, Color(0xFFC8E6C9)]),
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              spreadRadius: 1,
              blurRadius: 5,
              offset: const Offset(3, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.all(4.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    image,
                    fit: BoxFit.cover,
                    width: double.infinity,
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Partner home tile: a colourful gradient card with a frosted icon badge,
/// a faint watermark of the icon and the label in white.
/// Wallet balance in the drawer (next to Profile). Hidden until the wallet
/// feature launches — set to true to show it again.
const bool kShowWalletBalance = false;

class _CategoryCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final String? image;

  const _CategoryCard({
    Key? key,
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.image,
  }) : super(key: key);

  /// Two-stop gradient for each accent colour: a lighter top-left and a
  /// deeper bottom-right, so tiles look rich but stay readable.
  static List<Color> _gradientFor(Color c) {
    switch (c.value) {
      case 0xFF1D6C5C: // brand
        return const [Color(0xFF2BA58A), Color(0xFF15584A)];
      case 0xFF2563EB: // blue
        return const [Color(0xFF4F8DFD), Color(0xFF1D4ED8)];
      case 0xFF4F46E5: // indigo
        return const [Color(0xFF7C74F7), Color(0xFF3F37C9)];
      case 0xFFB45309: // amber
        return const [Color(0xFFF6A93B), Color(0xFFD9730D)];
      case 0xFF15803D: // green
        return const [Color(0xFF34C46F), Color(0xFF13843E)];
      case 0xFF7C3AED: // purple
        return const [Color(0xFFA472F7), Color(0xFF6D28D9)];
      case 0xFFBE123C: // rose
        return const [Color(0xFFF2617E), Color(0xFFC0264A)];
      case 0xFF0E7490: // cyan
        return const [Color(0xFF22B8D4), Color(0xFF0B7390)];
    }
    return [Color.lerp(c, Colors.white, 0.25)!, c];
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    final colors = _gradientFor(color);
    // Gradient + shadow on a plain DecoratedBox, with a transparency-type
    // Material just for the ripple, so nothing paints a square behind the
    // rounded corners.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        boxShadow: [
          BoxShadow(
            color: colors.last.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              children: [
                // Soft decorative circles.
                Positioned(
                  top: -28,
                  right: -22,
                  child: _blob(90, 0.12),
                ),
                Positioned(
                  bottom: -36,
                  left: -26,
                  child: _blob(80, 0.08),
                ),
                // Large faint watermark of the tile's icon.
                Positioned(
                  right: -10,
                  bottom: -12,
                  child: Icon(icon,
                      size: 84, color: Colors.white.withValues(alpha: 0.16)),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Frosted icon badge.
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35)),
                            ),
                            child: Icon(icon, color: Colors.white, size: 25),
                          ),
                          const Spacer(),
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.20),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.arrow_forward_rounded,
                                size: 15, color: Colors.white),
                          ),
                        ],
                      ),
                      // Expanded so a taller label (Kannada script or a
                      // large system font) is clipped with an ellipsis
                      // instead of overflowing the fixed-height tile.
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Text(
                            label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              shadows: [
                                Shadow(
                                    color: Color(0x33000000),
                                    blurRadius: 4,
                                    offset: Offset(0, 1)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _blob(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: alpha),
        ),
      );
}

/// A small item model for "Deals"/"Recommended"
class _SimpleItem {
  final String title;
  final String price;
  final String image;

  _SimpleItem({
    required this.title,
    required this.price,
    required this.image,
  });
}

class CartPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr("My Cart")),
      ),
      body: Center(
        child: Text(tr("This is the Cart Page (placeholder).")),
      ),
    );
  }
}

/// ------------------- HOME PAGE --------------------
class HomePage extends StatefulWidget {
  final Map<String, dynamic>? userData;
  final String? phoneNumber;

  const HomePage({
    Key? key,
    this.userData,
    this.phoneNumber,
  }) : super(key: key);

  @override
  _HomePageState createState() => _HomePageState();
}

/// -------------- STATE --------------
class _HomePageState extends State<HomePage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  // Guards the language dropdown against a second tap landing while the
  // first switch's setLocale-then-navigate sequence is still in flight —
  // tapping it again before that finishes could fire a second
  // pushAndRemoveUntil on a HomePage instance that's already mid-teardown
  // from the first one.
  bool _isChangingLocale = false;

  int _selectedIndex = 0;

  // Indexes (into ReelsController.clips) for the reel banner carousel —
  // computed once the first time clips are available, so the banner
  // doesn't re-shuffle on every unrelated rebuild. See
  // _buildCarouselSlideshow.
  List<int>? _reelBannerSample;

  /// The dynamic location name once fetched, e.g. "Bengaluru, KA"
  String? _locationName;

  String? _profileImageBase64;

  String? _profilePicUrl;
  bool _isLoadingPic = true;

  double walletBalance = 0;
  bool isWalletLoading = true;

  int _unreadNotificationCount = 0;

  Future<void> _fetchUnreadNotificationCount() async {
    final userId = UserSession.userId;
    if (userId == null || userId.isEmpty) return;

    try {
      final response = await http
          .post(
            Uri.parse('${KD.api}/app/get_notification_data'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'userId': userId}),
          )
          .timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['status'] == 'success') {
        final list = data['results']?[0]?['push_notifications'] ?? [];
        final unread = (list as List).where((n) => n['read'] != true).length;
        if (mounted) setState(() => _unreadNotificationCount = unread);
      }
    } catch (_) {
      // Leave the count as-is — it'll be retried the next time this
      // screen builds (e.g. returning from the notifications list).
    }
  }

  Future<void> _changeProfilePicture() async {
    final ImagePicker picker = ImagePicker();
    final XFile? pickedFile = await picker.pickImage(
      source: ImageSource.gallery, // Change to ImageSource.camera if desired
      maxWidth: 600,
      maxHeight: 600,
    );
    if (pickedFile != null) {
      File imageFile = File(pickedFile.path);
      final bytes = await imageFile.readAsBytes();
      String base64Image = base64Encode(bytes);
      setState(() {
        _profileImageBase64 = base64Image;
      });
      // Update Firebase with new profile image (assuming userData has 'uid')
      String uid = widget.userData?['uid'] ?? "";
      if (uid.isNotEmpty) {
        FirebaseDatabase.instance.ref("users").child(uid).update({
          'profileImage'.tr(): base64Image,
        });
      }
    }
  }

  void _showProfileUpdateDialog() {
    // Pre-fill controllers with current user details
    TextEditingController nameController =
        TextEditingController(text: widget.userData?['name'] ?? "".tr());
    TextEditingController emailController =
        TextEditingController(text: widget.userData?['email'] ?? "".tr());
    TextEditingController dobController =
        TextEditingController(text: widget.userData?['dob'] ?? "".tr());
    TextEditingController genderController =
        TextEditingController(text: widget.userData?['gender'] ?? "".tr());
    TextEditingController phoneController =
        TextEditingController(text: widget.userData?['phoneNumber'] ?? "".tr());

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(tr("Update_Profile")),
          content: SingleChildScrollView(
            child: Column(
              children: [
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(labelText: tr("name")),
                ),
                TextField(
                  controller: dobController,
                  decoration:
                      InputDecoration(labelText: tr("DOB_(YYYY-MM-DD)")),
                ),
                TextField(
                  controller: genderController,
                  decoration: InputDecoration(labelText: tr("Gender")),
                ),
                TextField(
                  controller: phoneController,
                  decoration: InputDecoration(labelText: tr("Mobile_Number")),
                  keyboardType: TextInputType.phone,
                ),
                TextField(
                  controller: emailController,
                  decoration: InputDecoration(labelText: tr("Email")),
                  keyboardType: TextInputType.emailAddress,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr("Cancel")),
            ),
            ElevatedButton(
              onPressed: () async {
                String uid = widget.userData?['uid'] ?? "";
                if (uid.isNotEmpty) {
                  await FirebaseDatabase.instance
                      .ref("users")
                      .child(uid)
                      .update({
                    'name': nameController.text,
                    'dob': dobController.text,
                    'gender': genderController.text,
                    'phoneNumber': phoneController.text,
                    'email': emailController.text,
                  });
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(tr("Profile_updated_successfully."))));
                }
                Navigator.pop(context);
              },
              child: Text(tr("Update")),
            ),
          ],
        );
      },
    );
  }

  init() async {
    final FirebaseAnalytics analytics = FirebaseAnalytics.instance;
    await analytics.logEvent(
      name: 'Dashboard',
      parameters: {
        'status': 'opened',
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _fetchLocation();
    _fetchProfilePic();
    _fetchWalletBalance();
    _fetchUnreadNotificationCount();
    // Pick up menu changes made on the web since the last login.
    RoleMenuService.refresh().then((changed) {
      if (changed && mounted) setState(() {});
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      showToastOverlay(
          context, 'Login_Successful._Welcome_to_Kisan_Desk!'.tr());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPendingNotification();
    });
  }

  void _checkPendingNotification() {
    final data = PushNotificationService.pendingNotificationData;

    if (data != null) {
      // clear it so it doesn't show again
      PushNotificationService.pendingNotificationData = null;

      // An order update (e.g. "accepted") opens the farmer's bookings
      // instead of the operator's accept/ignore popup.
      if (PushNotificationService.isOrderUpdate(data)) {
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const Ordertransactiontab()));
      } else {
        PushNotificationService.showRequestPopup(context, data);
      }
    }
  }

  Future<void> _fetchWalletBalance() async {
    final userId = UserSession.userId;

    if (userId == null) return;

    try {
      final response = await http.post(
        Uri.parse('${KD.api}/user/get_user_by_id'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'userId': UserSession.userId,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['status'] == 'success') {
          final results = data['results'];

          // This is the only place the app re-fetches the full user
          // record after login — previously only wallet_balance was read
          // from it and the rest (name, taluka, village, district, state,
          // pincode, ...) was discarded, so UserSession.user never got
          // anything fresher than the original verify_otp response.
          // PersonalDetailsScreen reads straight from UserSession.user,
          // which is why profile details could show stale/blank values.
          await UserSession.setUser(results);

          setState(() {
            walletBalance = double.tryParse(
                  results['wallet_balance'].toString(),
                ) ??
                0;

            isWalletLoading = false;
          });
        }
      } else {
        setState(() {
          isWalletLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        isWalletLoading = false;
      });
    }
  }

  Future<void> _fetchProfilePic() async {
    final userId = UserSession.userId;
    if (userId == null) {
      setState(() {
        _isLoadingPic = false;
      });
      return;
    }

    setState(() => _isLoadingPic = true);

    try {
      final response = await http.post(
        Uri.parse('${KD.api}/user/get_profile_pic'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'userId': userId}),
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        final String? imageUrl = json['profile_url']?.toString().trim();

        setState(() {
          _profilePicUrl = imageUrl;
          _isLoadingPic = false;
        });
      } else {
        setState(() => _isLoadingPic = false);
      }
    } catch (e) {
      setState(() => _isLoadingPic = false);
    }
  }

  void showToastOverlay(BuildContext context, String message) {
    final overlay = Overlay.of(context);
    final overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).size.height - 200,
        left: 20,
        right: 20,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color.fromARGB(255, 238, 238, 238),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(color: Colors.black, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Insert overlay
    overlay.insert(overlayEntry);

    // Remove after delay
    Future.delayed(const Duration(seconds: 2), () {
      overlayEntry.remove();
    });
  }

  /// 1) Determine position using geolocator
  Future<Position> _determinePosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Check if location services are enabled
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return Future.error(tr('Location_services_are_disabled'));
    }

    // Check permission
    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return Future.error(tr('Location_permissions_are_denied'));
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return Future.error(
        tr('Location_permissions_are_permanently_denied,_we_cannot_request_permission.'),
      );
    }

    // If all good, get position
    return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high);
  }

  /// 2) Reverse geocode to city, state
  Future<void> _fetchLocation() async {
    try {
      Position position = await _determinePosition();
      List<geocod.Placemark> placemarks = await geocod.placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isNotEmpty) {
        final place = placemarks[0];
        final city = place.locality ?? tr("Unknown_City");
        final state = place.administrativeArea ?? tr("Unknown_State");
        final locationStr = "$city, $state";

        setState(() {
          _locationName = locationStr;
        });
      } else {
        setState(() {
          _locationName = tr("unknown_location");
        });
      }
    } catch (e) {
      setState(() {
        _locationName = tr("Location_Error");
      });
    }
  }

  // Bottom nav
  void _onItemTapped(int index) {
    if (index == 3) {
      // "Add" is an action, not a tab — don't change the selected tab.
      _openAddPost();
      return;
    }

    setState(() => _selectedIndex = index);

    if (index == 1) {
      // Reels (center tab) — searchable listing, not straight into the
      // full-screen player.
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const ReelsListingPage(),
        ),
      );
    } else if (index == 2) {
      // Navigate to MarketPage
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MarketPage(),
        ),
      );
    }
  }

  Future<void> _openAddPost() async {
    final user = UserSession.user ?? {};
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddMarketPostPage(
          userData: user,
          phoneNumber: (user['phone'] ?? '').toString(),
          isUserExists: true,
        ),
      ),
    );
  }

  Future<void> _pickProfilePicture() async {
    final ImagePicker picker = ImagePicker();
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: Icon(Icons.camera_alt, color: Colors.black54),
                title: Text(tr('Take_Photo'),
                    style: TextStyle(color: Colors.black54)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final XFile? pickedFile = await picker.pickImage(
                    source: ImageSource.camera,
                    maxWidth: 600,
                    maxHeight: 600,
                  );
                  await _handleProfileImage(pickedFile);
                },
              ),
              ListTile(
                leading: Icon(Icons.photo_library, color: Colors.black54),
                title: Text(tr('Choose_from_Gallery'),
                    style: TextStyle(color: Colors.black54)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final XFile? pickedFile = await picker.pickImage(
                    source: ImageSource.gallery,
                    maxWidth: 600,
                    maxHeight: 600,
                  );
                  await _handleProfileImage(pickedFile);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleProfileImage(XFile? pickedFile) async {
    if (pickedFile == null) {
      showAppMessageDialog(context,
          message: tr("No_image_selected."), isError: true);
      return;
    }
    try {
      File imageFile = File(pickedFile.path);
      final bytes = await imageFile.readAsBytes();
      String base64Image = base64Encode(bytes);
      setState(() {
        _profileImageBase64 = base64Image;
      });
      // Update Firebase (assuming userData has a 'uid' field)
      String uid = widget.userData?['uid'] ?? "";
      if (uid.isNotEmpty) {
        FirebaseDatabase.instance.ref("users").child(uid).update({
          'profileImage': base64Image,
        });
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr("Profile_image_updated_successfully"))),
      );
    } catch (e) {
      showAppMessageDialog(context,
          message: tr("Failed_to_update_image"), isError: true);
    }
  }

  Future<void> _openTerms() async {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const AppWebView(
          url: ApiConstants.termsAndConditionURL,
          title: "Terms & Condition",
        ),
      ),
    );
  }

  Future<void> _openPrivacyPolicy() async {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const AppWebView(
          url: ApiConstants.privacyPolicyURL,
          title: "Privacy Policy",
        ),
      ),
    );
  }

  void _showExpandedImage(BuildContext context, String imageUrl) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(20),
        child: AspectRatio(
          aspectRatio: 3 / 4, // 3:4 ratio
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              imageUrl,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                return progress == null
                    ? child
                    : const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      );
              },
              errorBuilder: (context, error, stackTrace) {
                return const BlankAvatar(
                    width: double.infinity, height: double.infinity);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    return Drawer(
      backgroundColor: Colors.white,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 54, 20, 22),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color.fromARGB(255, 20, 82, 68),
                  Color.fromARGB(255, 29, 108, 92),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        if (_profilePicUrl != null &&
                            _profilePicUrl!.isNotEmpty) {
                          _showExpandedImage(context, _profilePicUrl!);
                        }
                      },
                      child: CircleAvatar(
                        radius: 32,
                        backgroundColor: Colors.white24,
                        child: _isLoadingPic
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : ClipOval(
                                child: _profilePicUrl != null &&
                                        _profilePicUrl!.isNotEmpty
                                    ? Image.network(
                                        _profilePicUrl!,
                                        width: 64,
                                        height: 64,
                                        fit: BoxFit.cover,
                                        loadingBuilder:
                                            (context, child, progress) {
                                          return progress == null
                                              ? child
                                              : const CircularProgressIndicator(
                                                  color: Colors.white,
                                                  strokeWidth: 2,
                                                );
                                        },
                                        errorBuilder:
                                            (context, error, stackTrace) {
                                          return const BlankAvatar(
                                              width: 64, height: 64);
                                        },
                                      )
                                    : const BlankAvatar(width: 64, height: 64),
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            UserSession.user?['full_name'] ?? tr('Guest'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if ((UserSession.user?['phone'] ?? '')
                              .toString()
                              .isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              UserSession.user!['phone'].toString(),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                _drawerTile(
                  icon: Icons.person_outline,
                  title: tr("Profile"),
                  trailing: kShowWalletBalance
                      ? Text(
                          isWalletLoading
                              ? tr('Loading...')
                              : '${tr('Wallet_Balance')}: ₹${walletBalance.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.black54),
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => PersonalDetailsScreen()),
                    );
                  },
                ),
                // Dealer/Retailer/Delivery/Machine partner accounts reach
                // their dashboard via their own tiles in the categories
                // section now (see _buildCategoriesSection) — this drawer
                // entry is only for accounts with no recognized category
                // (internal/unrecognized), who get no tiles there at all.
                if (_showPartnerDashboardDrawerEntry)
                  _drawerTile(
                    icon: Icons.dashboard_outlined,
                    title: tr("Partner_Dashboard"),
                    onTap: () async {
                      Navigator.pop(context);
                      await switchToPartnerMode(context);
                    },
                  ),
                _drawerTile(
                  icon: Icons.privacy_tip_outlined,
                  title: tr("Privacy_Policy"),
                  onTap: () {
                    Navigator.pop(context);
                    _openPrivacyPolicy();
                  },
                ),
                _drawerTile(
                  icon: Icons.description_outlined,
                  title: tr("Terms_&_Conditions"),
                  onTap: () {
                    Navigator.pop(context);
                    _openTerms();
                  },
                ),
                _drawerTile(
                  icon: Icons.support_agent_outlined,
                  title: tr("Support"),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => SupportPage()),
                    );
                  },
                ),
                _drawerTile(
                  icon: Icons.info_outline,
                  title: tr("Version"),
                  trailing: Text(
                    tr("v1.0.0"),
                    style: const TextStyle(fontSize: 12, color: Colors.black45),
                  ),
                  onTap: () => Navigator.pop(context),
                ),
                const Divider(height: 24, indent: 20, endIndent: 20),
                _drawerTile(
                  icon: Icons.logout,
                  iconColor: Colors.red.shade400,
                  titleColor: Colors.red.shade400,
                  title: tr("Logout"),
                  onTap: () async {
                    Navigator.pop(context);

                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (BuildContext context) {
                        return AlertDialog(
                          title: Text("Are_you_sure_you_want_to_log_out?".tr(),
                              style: TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w500)),
                          actionsAlignment: MainAxisAlignment.spaceBetween,
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(false),
                              child: Text(
                                "Cancel".tr(),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(true),
                              child: Text(
                                "Logout".tr(),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 17,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );

                    if (confirm == true) {
                      await UserSession.logout();
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                            builder: (context) => KisanDeskScreen()),
                        (route) => false,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _drawerTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Widget? trailing,
    Color? iconColor,
    Color? titleColor,
  }) {
    return ListTile(
      leading: Icon(icon,
          color: iconColor ?? const Color.fromARGB(255, 29, 108, 92)),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
          color: titleColor,
        ),
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }

  Future<void> _handleBackPress() async {
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
      return;
    }
    final confirmed = await showAppConfirmDialog(
      context,
      title: tr('Exit_App'),
      message: tr('Are_you_sure_you_want_to_exit?'),
    );
    if (confirmed) {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackPress();
      },
      child: Scaffold(
        key: _scaffoldKey,
        drawer: _buildDrawer(context),
        // Full-screen gradient behind everything
        body: Stack(
          children: [
            // 1) Gradient from top to bottom
            Container(
              decoration: BoxDecoration(
                color: Color.fromARGB(255, 29, 108, 92),
              ),
            ), //

            // 2) Main scrollable content
            SafeArea(
              // Header scrolls with the content; the light body panel below
              // always fills the rest of the screen, so the teal background
              // never shows under a short tile list.
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // (a) Top row: user avatar, language dropdown, favorites, notifications
                        Padding(
                          padding: const EdgeInsets.only(
                              left: 12, right: 12, top: 8, bottom: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Builder(
                                    builder: (context) => IconButton(
                                      icon: Icon(Icons.menu,
                                          color: Colors.white, size: 30),
                                      onPressed: () {
                                        Scaffold.of(context).openDrawer();

                                        _fetchWalletBalance();
                                        _fetchProfilePic();
                                      },
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr("KisanDesk"),
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      SizedBox(height: 2),
                                      Row(
                                        children: [
                                          Icon(Icons.location_on_outlined,
                                              color: Colors.white, size: 16),
                                          SizedBox(width: 4),
                                          Text(
                                            _locationName ?? tr("Fetching...."),
                                            style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 8),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      icon: Image.asset(
                                        'assets/lang.png',
                                        height: 24,
                                        width: 24,
                                        color: Colors.white,
                                      ),
                                      items: <String>[
                                        'English',
                                        'ಕನ್ನಡ',
                                        // 'Hindi',
                                        // 'Marathi'
                                      ].map((String value) {
                                        final isSelected = (value ==
                                                    'English' &&
                                                context.locale.languageCode ==
                                                    'en') ||
                                            (value == 'ಕನ್ನಡ' &&
                                                context.locale.languageCode ==
                                                    'kn');
                                        return DropdownMenuItem<String>(
                                          value: value,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(value),
                                              if (isSelected) ...[
                                                const SizedBox(width: 6),
                                                const Icon(Icons.check,
                                                    size: 16,
                                                    color: Colors.green),
                                              ],
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                      onChanged: (String? newValue) async {
                                        if (newValue != null &&
                                            !_isChangingLocale) {
                                          _isChangingLocale = true;
                                          Locale selectedLocale;
                                          switch (newValue.toLowerCase()) {
                                            case 'ಕನ್ನಡ':
                                              selectedLocale = Locale('kn');
                                              break;
                                            case 'english':
                                              selectedLocale = Locale('en');
                                              break;
                                            case 'hindi':
                                              selectedLocale = Locale('hi');
                                              break;
                                            case 'marathi':
                                              selectedLocale = Locale('mr');
                                              break;
                                            default:
                                              selectedLocale = Locale('en');
                                          }
                                          await context
                                              .setLocale(selectedLocale);
                                          Get.updateLocale(selectedLocale);
                                          if (!context.mounted) return;
                                          // Most of the app reads strings via
                                          // the plain tr('key') function rather
                                          // than context.tr(), so already-built
                                          // screens don't automatically rebuild
                                          // when the locale changes. Resetting
                                          // navigation to a fresh HomePage
                                          // forces every tr() call to run again
                                          // under the new locale immediately —
                                          // same pattern RoleSwitch uses when
                                          // switching roles.
                                          Navigator.of(context)
                                              .pushAndRemoveUntil(
                                            MaterialPageRoute(
                                                builder: (_) => HomePage()),
                                            (route) => false,
                                          );
                                        }
                                      },
                                    ),
                                  ),
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      IconButton(
                                        icon: Icon(Icons.notifications_none,
                                            color: Colors.white),
                                        onPressed: () async {
                                          await Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                                builder: (context) =>
                                                    AllNotificationPage()),
                                          );
                                          _fetchUnreadNotificationCount();
                                        },
                                      ),
                                      if (_unreadNotificationCount > 0)
                                        Positioned(
                                          right: 6,
                                          top: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 4, vertical: 1),
                                            constraints: const BoxConstraints(
                                                minWidth: 16, minHeight: 16),
                                            decoration: BoxDecoration(
                                              color: Colors.red,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                  color: Colors.white,
                                                  width: 1),
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              _unreadNotificationCount > 99
                                                  ? '99+'
                                                  : '$_unreadNotificationCount',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // (c) Light body panel. A plain box adapter: the tile grid
                  // can't report an intrinsic height, so it must not sit
                  // inside SliverFillRemaining (that throws and blanks the
                  // whole screen).
                  SliverToBoxAdapter(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Color(0xFFF4F6F9),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(24),
                          topRight: Radius.circular(24),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            // 1) Carousel (Farmer accounts only)
                            if (_isFarmerCategory) ...[
                              _buildCarouselSlideshow(),
                              SizedBox(height: 16),
                            ],

                            // 2) Categories / Dashboard
                            _buildCategoriesSection(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Empty filler in the panel colour, so the teal background
                  // never shows below a short tile list.
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: ColoredBox(color: Color(0xFFF4F6F9)),
                  ),
                ],
              ),
            ),
          ],
        ),

        // (d) BOTTOM NAV
        bottomNavigationBar: BottomNavigationBar(
          type: BottomNavigationBarType.fixed,
          backgroundColor: Color.fromARGB(255, 29, 108, 92),
          selectedItemColor: Colors.white,
          unselectedItemColor: Colors.white,
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          items: <BottomNavigationBarItem>[
            BottomNavigationBarItem(
              icon: Icon(Icons.home),
              label: tr('Home'),
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.video_collection_outlined),
              label: tr('Reels'),
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.business_sharp),
              label: tr('Market'),
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.add_circle_outline),
              label: tr('Add_Post'),
            ),
          ],
        ),
      ),
    );
  }

  /// -----------------------------------------
  /// carousel for mandirates
  Widget _buildMandiRatesCarousel() {
    return FutureBuilder<List<MandiRate>>(
      future: fetchTopMandiRates(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            height: 110,
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasError || !snapshot.hasData) {
          return Container(
            height: 110,
            child: Center(child: Text(tr("Error_loading_mandi_rates"))),
          );
        }

        final rates = snapshot.data!;
        return CarouselSlider(
          options: CarouselOptions(
            height: 60,
            autoPlay: true,
            enlargeCenterPage: true,
            viewportFraction: 1.0,
          ),
          items: rates.map((rate) {
            return GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => MandiRatesPage()),
                );
              },
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFFE8F5E9),
                      Color(0xFFFFF9C4),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.green,
                    width: 2.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.25),
                      blurRadius: 8,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Combined Text
                            Expanded(
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: [
                                  Flexible(
                                    child: Text(
                                      '${rate.commodity}',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF4CAF50),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ),
                                  SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      '${rate.market}',
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: Colors.black,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ),
                                  SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      '₹${rate.maxPrice}',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  /// -----------------------------------------
  /// Second Carousel (2nd slideshow) — a small curated/shuffled sample of
  /// the reel catalogue, not the whole thing (that's what the Reels
  /// dashboard grid is for). Reels come from the Firestore-backed
  /// ReelsController, so this rebuilds once they've loaded.
  Widget _buildCarouselSlideshow() {
    return Obx(() {
      final reels = Get.find<ReelsController>();
      if (reels.clips.isEmpty) {
        return const ReelBannerLoadingPlaceholder(height: 150);
      }
      // Cached so the banner doesn't re-shuffle (and jump around) on every
      // unrelated Obx rebuild — only computed once per HomePage lifetime,
      // the first time clips are available.
      final sampleOrder =
          (_reelBannerSample ??= reels.shuffledOrder().take(10).toList());
      final order = sampleOrder.where((i) => i < reels.clips.length).toList();

      return Container(
        height: 150,
        child: CarouselSlider(
          options: CarouselOptions(
            height: 150,
            autoPlay: true,
            enlargeCenterPage: true,
            viewportFraction: 1.0,
          ),
          items: order.asMap().entries.map((entry) {
            final position = entry.key;
            final clip = reels.clips[entry.value];
            return Builder(
              builder: (BuildContext context) {
                return GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ReelsPage(
                        initialIndex: position,
                        order: order,
                      ),
                    ),
                  ),
                  child: Container(
                    margin: EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ReelBannerPreview(clip: clip),
                          Positioned(
                            left: 10,
                            bottom: 10,
                            right: 40,
                            child: Text(
                              tr(clip.label),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                shadows: [
                                  Shadow(
                                    color: Colors.black87,
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          }).toList(),
        ),
      );
    });
  }

  /// The 4 Partner categories with their own dashboard tile set (see
  /// _buildPartnerCategoryTiles) — Farmer and everyone else
  /// (internal/unrecognized) are handled separately.
  static const _kPartnerTileCategories = {
    'dealer',
    'retailer',
    'delivery',
    'machine partner',
    'machine',
  };

  String get _normalizedAccountCategory =>
      (UserSession.accountCategory ?? '').trim().toLowerCase();

  bool get _isPartnerTileCategory =>
      (_menuTiles?.isNotEmpty ?? false) ||
      _kPartnerTileCategories.contains(_normalizedAccountCategory) ||
      UserSession.isExternalMachineOwner ||
      UserSession.isExternalMachineOperator;

  bool get _isFarmerCategory {
    final category = _normalizedAccountCategory;
    return category.isEmpty || category == 'farmer';
  }

  /// Accounts with no recognized category (internal/unrecognized) get no
  /// tiles in _buildCategoriesSection at all, so they need the drawer's
  /// "Partner_Dashboard" entry as their only way to reach a dashboard.
  bool get _showPartnerDashboardDrawerEntry =>
      !_isFarmerCategory && !_isPartnerTileCategory;

  /// Categories section. Farmer accounts see a "Categories" heading with the
  /// usual Fertilizers/Machinery/Market/Partner tiles. Dealer/Retailer/
  /// Delivery/Machine partner accounts see just their own role-specific
  /// tiles, with no heading (see _buildPartnerCategoryTiles). Accounts with no recognized category
  /// (internal/unrecognized) get neither — nothing here to show them yet,
  /// so this section is omitted entirely and they reach their dashboard
  /// via the drawer's "Partner_Dashboard" entry instead (see
  /// _buildDrawer).
  Widget _buildCategoriesSection() {
    if (_showPartnerDashboardDrawerEntry) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isFarmerCategory) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              tr('categories'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E293B),
                letterSpacing: 0.2,
              ),
            ),
          ),
          SizedBox(height: 12),
        ],
        _buildCategoriesGrid(),
        SizedBox(height: 16),
      ],
    );
  }

  /// A Dealer/Retailer tile that resolves the store scope, then opens [page].
  _CategoryDef _partnerTile(
      IconData icon, Color color, String label, Widget page,
      {String? image}) {
    return _CategoryDef(
      icon: icon,
      color: color,
      label: label,
      image: image,
      onTap: () async {
        await resolvePartnerStoreInfo();
        if (!mounted) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      },
    );
  }

  /// Dealer/Retailer/Delivery/Machine partner accounts get their own tile
  /// set here instead of the farmer catalog tiles — each tile navigates
  /// straight to its dashboard screen (no separate chooser page). Returns
  /// null for Farmer/internal/unrecognized accounts, who use the
  /// farmer tile set (internal/unrecognized instead reach their dashboard
  /// via the drawer's "Partner_Dashboard" entry — see _buildDrawer).
  /// A tile that just opens [page], with no store lookup first.
  _CategoryDef _pageTile(IconData icon, Color color, String label, Widget page,
      {String? image}) {
    return _CategoryDef(
      icon: icon,
      color: color,
      label: label,
      image: image,
      onTap: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
    );
  }

  /// External Retailer super admins (store owners) also manage their store's
  /// users and cash flow.
  bool get _isRetailerSuperAdmin =>
      UserSession.isExternalRetailer &&
      (UserSession.accountRole ?? '').trim().toLowerCase() == 'super_admin';

  _CategoryDef _storeUsersTile() => _partnerTile(
      Icons.group_outlined,
      _TileColors.indigo,
      tr('Tile_Store_Users'),
      const StoreUsersPage());

  _CategoryDef _expenditureTile() => _partnerTile(
      Icons.account_balance_outlined,
      _TileColors.cyan,
      tr('Tile_Expenditure'),
      const StoreExpenditurePage());

  /// Tiles from the role menu (`role_menu/get_role_menu`), in the order
  /// the API lists them. Web routes with no app screen are skipped, and
  /// two routes that open the same screen give one tile. Null when there's
  /// no usable menu, so callers fall back to the built-in tile sets.
  List<_CategoryDef>? get _menuTiles {
    final menu = RoleMenuService.cached;
    if (menu == null || menu.isEmpty) return null;
    final category = _normalizedAccountCategory;
    final tiles = <_CategoryDef>[];
    final seen = <String>{};
    void add(String key, _CategoryDef tile) {
      if (seen.add(key)) tiles.add(tile);
    }

    for (final item in menu) {
      final route = item.route.toLowerCase().trim();
      bool ends(String suffix) => route.endsWith(suffix);
      if (ends('/machinery-dashboard')) {
        add(
            'machine_dashboard',
            _pageTile(
                Icons.dashboard_outlined,
                _TileColors.brand,
                tr('Tile_Dashboard'),
                MachineOwnerStatsPage(
                    forOperator: UserSession.isExternalMachineOperator),
                image: 'assets/dashboard/tile_main_dashboard.png'));
      } else if (ends('/machinery-list')) {
        add(
            'machineries',
            _pageTile(Icons.agriculture_outlined, _TileColors.amber,
                tr('Tile_Machineries'), const ListMyMachinesPage()));
      } else if (ends('/machine-request-orders')) {
        add(
            'machine_orders',
            _pageTile(Icons.assignment_outlined, _TileColors.blue,
                tr('Tile_Machine_Orders'), const MachineRequestOrdersPage()));
      } else if (ends('/machine-credit')) {
        // Credit is the owner's ledger; operators don't get it.
        if (UserSession.isExternalMachineOwner) {
          add(
              'machine_credit',
              _pageTile(Icons.account_balance_wallet_outlined, _TileColors.rose,
                  tr('Tile_Credit'), const MachineCreditPage(),
                  image: 'assets/dashboard/tile_credit.png'));
        }
      } else if (ends('/machine-owner-operators')) {
        add(
            'operators',
            _pageTile(Icons.engineering_outlined, _TileColors.purple,
                tr('Tile_Operators'), const MachineOwnerOperatorsPage()));
      } else if (ends('/dealer-preorder/incoming-orders')) {
        add(
            'incoming',
            _partnerTile(
                Icons.move_to_inbox_outlined,
                _TileColors.blue,
                tr('Incoming_Orders'),
                const PartnerOrdersPage(incoming: true)));
      } else if (ends('/dealer-preorder/assigned-deliveries') ||
          ends('/my-deliveries')) {
        add(
            'deliveries',
            _CategoryDef(
              icon: Icons.local_shipping_outlined,
              color: _TileColors.blue,
              label: tr('My_Deliveries'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DeliveryRequestsScreen(
                    deliveryPartnerId: UserSession.userId ?? '',
                  ),
                ),
              ),
            ));
      } else if (ends('/dealer-preorder')) {
        add(
            'preorder',
            _partnerTile(Icons.pending_actions_outlined, _TileColors.purple,
                tr('Preorder'), const PartnerOrdersPage(),
                image: 'assets/dashboard/tile_preorder.png'));
      } else if (route == '/admin/dashboard' ||
          route == '/super-admin/dashboard') {
        add(
            'main_dashboard',
            _partnerTile(Icons.dashboard_outlined, _TileColors.brand,
                tr('Main_Dashboard'), const PartnerMainDashboardPage(),
                image: 'assets/dashboard/tile_main_dashboard.png'));
      } else if (ends('/manage-ledger')) {
        add(
            'ledger',
            _partnerTile(
                Icons.receipt_long_outlined,
                _TileColors.indigo,
                tr('Order_Ledger'),
                PartnerLedgerPage(
                    direction: category == 'retailer' ? 'purchase' : 'sale'),
                image: 'assets/dashboard/tile_order_ledger.png'));
      } else if (ends('/kisandesk-catalog-products')) {
        add(
            'catalog',
            _partnerTile(Icons.menu_book_outlined, _TileColors.cyan,
                tr('Product_Catalog'), const DealerCatalogPage()));
      } else if (ends('/dealer-inventory')) {
        add(
            'inventory',
            _partnerTile(Icons.inventory_2_outlined, _TileColors.amber,
                tr('Tile_Inventory'), const DealerInventoryPage(),
                image: 'assets/dashboard/tile_inventory.png'));
      } else if (ends('/retailer-inventory')) {
        add(
            'inventory',
            _partnerTile(Icons.inventory_2_outlined, _TileColors.amber,
                tr('Tile_Inventory'), const FpoInventoryDashboard(),
                image: 'assets/dashboard/tile_inventory.png'));
      } else if (ends('/manage-pesticides-sales')) {
        add(
            'sales',
            _partnerTile(Icons.point_of_sale_outlined, _TileColors.green,
                tr('Tile_Sales'), const FpoSalesDashboard(),
                image: 'assets/dashboard/tile_sales.png'));
      } else if (ends('/manage-credit')) {
        add(
            'credit',
            _partnerTile(Icons.account_balance_wallet_outlined,
                _TileColors.rose, tr('Tile_Credit'), const FpoCreditDashboard(),
                image: 'assets/dashboard/tile_credit.png'));
      }
      else if (ends('/store-users') && _isRetailerSuperAdmin) {
        add('store_users', _storeUsersTile());
      } else if (ends('/manage-cashflow') && _isRetailerSuperAdmin) {
        add('expenditure', _expenditureTile());
      }
      // Anything else (store/user admin pages, …) has no app screen yet.
    }
    return tiles.isEmpty ? null : tiles;
  }

  List<_CategoryDef>? _buildPartnerCategoryTiles(String category) {
    // Role-managed menu first; the fixed sets below are the fallback.
    final fromMenu = _menuTiles;
    if (fromMenu != null) return fromMenu;

    // External machine owners (super_admin).
    if (UserSession.isExternalMachineOwner) {
      return [
        _pageTile(Icons.dashboard_outlined, _TileColors.brand,
            tr('Tile_Dashboard'), const MachineOwnerStatsPage(),
            image: 'assets/dashboard/tile_main_dashboard.png'),
        _pageTile(Icons.agriculture_outlined, _TileColors.amber,
            tr('Tile_Machineries'), const ListMyMachinesPage()),
        _pageTile(Icons.assignment_outlined, _TileColors.blue,
            tr('Tile_Machine_Orders'), const MachineRequestOrdersPage()),
        _pageTile(Icons.engineering_outlined, _TileColors.purple,
            tr('Tile_Operators'), const MachineOwnerOperatorsPage()),
        _pageTile(Icons.account_balance_wallet_outlined, _TileColors.rose,
            tr('Tile_Credit'), const MachineCreditPage(),
            image: 'assets/dashboard/tile_credit.png'),
      ];
    }
    // External machine-owner operators: Dashboard and Machine Orders only.
    if (UserSession.isExternalMachineOperator) {
      return [
        _pageTile(
            Icons.dashboard_outlined,
            _TileColors.brand,
            tr('Tile_Dashboard'),
            const MachineOwnerStatsPage(forOperator: true),
            image: 'assets/dashboard/tile_main_dashboard.png'),
        _pageTile(Icons.assignment_outlined, _TileColors.blue,
            tr('Tile_Machine_Orders'), const MachineRequestOrdersPage()),
      ];
    }
    if (category == 'dealer') {
      return [
        _partnerTile(
          Icons.move_to_inbox_outlined,
          _TileColors.blue,
          tr('Incoming_Orders'),
          const PartnerOrdersPage(incoming: true),
        ),
        _partnerTile(
          Icons.dashboard_outlined,
          _TileColors.brand,
          tr('Main_Dashboard'),
          const PartnerMainDashboardPage(),
          image: 'assets/dashboard/tile_main_dashboard.png',
        ),
        _partnerTile(
          Icons.receipt_long_outlined,
          _TileColors.indigo,
          tr('Order_Ledger'),
          const PartnerLedgerPage(direction: 'sale'),
          image: 'assets/dashboard/tile_order_ledger.png',
        ),
        _partnerTile(
          Icons.menu_book_outlined,
          _TileColors.cyan,
          tr('Product_Catalog'),
          const DealerCatalogPage(),
        ),
        _partnerTile(
          Icons.inventory_2_outlined,
          _TileColors.amber,
          tr('Tile_Inventory'),
          const DealerInventoryPage(),
          image: 'assets/dashboard/tile_inventory.png',
        ),
        _partnerTile(
          Icons.point_of_sale_outlined,
          _TileColors.green,
          tr('Tile_Sales'),
          const FpoSalesDashboard(),
          image: 'assets/dashboard/tile_sales.png',
        ),
        _partnerTile(
          Icons.account_balance_wallet_outlined,
          _TileColors.rose,
          tr('Tile_Credit'),
          const FpoCreditDashboard(),
          image: 'assets/dashboard/tile_credit.png',
        ),
      ];
    }
    if (category == 'retailer') {
      // Main Dashboard, Preorder and Order Ledger are only for external
      // retailers; everyone else sees Sales, Credit and Inventory in the
      // same relative order.
      final external = UserSession.isExternalRetailer;
      return [
        if (external)
          _partnerTile(
            Icons.dashboard_outlined,
            _TileColors.brand,
            tr('Main_Dashboard'),
            const PartnerMainDashboardPage(),
            image: 'assets/dashboard/tile_main_dashboard.png',
          ),
        _partnerTile(
          Icons.point_of_sale_outlined,
          _TileColors.green,
          tr('Tile_Sales'),
          const FpoSalesDashboard(),
          image: 'assets/dashboard/tile_sales.png',
        ),
        if (external)
          _partnerTile(
            Icons.pending_actions_outlined,
            _TileColors.purple,
            tr('Preorder'),
            const PartnerOrdersPage(),
            image: 'assets/dashboard/tile_preorder.png',
          ),
        _partnerTile(
          Icons.account_balance_wallet_outlined,
          _TileColors.rose,
          tr('Tile_Credit'),
          const FpoCreditDashboard(),
          image: 'assets/dashboard/tile_credit.png',
        ),
        _partnerTile(
          Icons.inventory_2_outlined,
          _TileColors.amber,
          tr('Tile_Inventory'),
          const FpoInventoryDashboard(),
          image: 'assets/dashboard/tile_inventory.png',
        ),
        if (external)
          _partnerTile(
            Icons.receipt_long_outlined,
            _TileColors.indigo,
            tr('Order_Ledger'),
            const PartnerLedgerPage(direction: 'purchase'),
            image: 'assets/dashboard/tile_order_ledger.png',
          ),
        if (_isRetailerSuperAdmin) ...[
          _expenditureTile(),
          _storeUsersTile(),
        ],
      ];
    }
    if (category == 'delivery') {
      return [
        _CategoryDef(
          icon: Icons.local_shipping_outlined,
          color: _TileColors.blue,
          label: tr('My_Deliveries'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DeliveryRequestsScreen(
                deliveryPartnerId: UserSession.userId ?? '',
              ),
            ),
          ),
        ),
      ];
    }
    if (category == 'machine partner' || category == 'machine') {
      return [
        _CategoryDef(
          icon: Icons.agriculture_outlined,
          color: _TileColors.amber,
          label: tr('Machine_Rental_Partner'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ListMyMachinesPage()),
          ),
        ),
      ];
    }
    return null;
  }

  /// -----------------------------------------
  /// 6 Categories Grid
  Widget _buildCategoriesGrid() {
    final partnerTiles = _buildPartnerCategoryTiles(_normalizedAccountCategory);

    // Labours and Doctors are intentionally left out — not currently
    // supported services. See _categoryMap for the matching tap targets.
    final List<_CategoryDef> categories = partnerTiles ??
        [
          _CategoryDef(
              icon: Icons.eco_outlined,
              color: _TileColors.green,
              photo: 'assets/fertilizersnew.png',
              label: tr('Fertilizers')),
          _CategoryDef(
              icon: Icons.agriculture_outlined,
              color: _TileColors.amber,
              photo: 'assets/machinerynew.png',
              label: tr('Machinery')),
          _CategoryDef(
              icon: Icons.storefront_outlined,
              color: _TileColors.blue,
              photo: 'assets/market_tile.png',
              label: tr('Market')),
          // Farmer accounts (per `verify_otp`'s `result.role`) don't get
          // the Partner tile — they see a "Govt Schemes" placeholder
          // instead. Everyone else keeps the Partner tile, which opens
          // the Partner module (Machine Rental / Agro-FPO), the exact
          // same destination as tapping "Partner" in the app-bar switch.
          if (UserSession.accountRole == UserSession.kRoleFarmer)
            _CategoryDef(
                icon: Icons.account_balance_outlined,
                color: _TileColors.indigo,
                photo: 'assets/govtschemes.png',
                label: tr('Govt Schemes'))
          else
            _CategoryDef(
                icon: Icons.handshake_outlined,
                color: _TileColors.brand,
                photo: 'assets/partner.PNG',
                label: tr('Partner')),
        ];

    // user_category "Farmer" keeps the original photo tiles; every other
    // category gets the icon tiles below.
    if (partnerTiles == null && _normalizedAccountCategory == 'farmer') {
      return LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth = (constraints.maxWidth - 10) / 2;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: categories.length,
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: cardWidth / (cardWidth * 1.15),
            ),
            itemBuilder: (context, index) {
              final category = categories[index];
              return _PhotoCategoryCard(
                image: category.photo!,
                label: category.label,
                onTap: category.onTap ?? () => _handleCategoryTap(index),
              );
            },
          );
        },
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: categories.length,
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        // Fixed height rather than an aspect ratio, so tiles stay compact
        // on wide phones and the two-line labels always fit.
        mainAxisExtent: 120,
      ),
      itemBuilder: (context, index) {
        final category = categories[index];
        return _CategoryCard(
          icon: category.icon,
          color: category.color,
          image: category.image,
          label: category.label,
          onTap: category.onTap ?? () => _handleCategoryTap(index),
        );
      },
    );
  }

  /// -----------------------------------------
  /// "Deals of the Day" horizontal slider
  Widget _buildDealsOfDay() {
    final List<_SimpleItem> deals = [
      _SimpleItem(
          title: tr("Fertilizer Combo"),
          price: "\$25",
          image: "assets/pesticide.webp"),
      _SimpleItem(
          title: tr("Bulk Seeds"),
          price: "\$40",
          image: "assets/addatiimage3.jpg"),
      _SimpleItem(
          title: tr("Tractor Tools"),
          price: "\$55",
          image: "assets/machines.webp"),
      _SimpleItem(
          title: tr("Cow Feed"), price: "\$20", image: "assets/cattle.jpg"),
    ];

    return Container(
      height: 150,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: deals.length,
        itemBuilder: (context, index) {
          final item = deals[index];
          return GestureDetector(
            onTap: () {
              // If you want to navigate somewhere else
            },
            child: Container(
              width: 130,
              margin: EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 5,
                    offset: Offset(2, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(12)),
                    child: Image.asset(
                      item.image,
                      height: 80,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    item.title,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  SizedBox(height: 3),
                  Text(
                    item.price,
                    style: TextStyle(color: Colors.green[700], fontSize: 13),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Category Tapped — indices must match the visible order built in
  /// _buildCategoriesGrid() (Fertilizers, Machinery, Market, Partner).
  /// Index 3 (Partner) is handled separately in _handleCategoryTap — it
  /// switches role + navigates rather than pushing a static page, so it
  /// has no entry here.
  final Map<int, Map<String, dynamic>> _categoryMap = {
    0: {'page': FertilizerListScreen(), 'key': ''},
    1: {'page': MachineryRentPage(), 'key': 'machinery'},
    2: {'page': MarketPage(), 'key': ''},
    // {'page': ListOfLaboursPage(), 'key': 'labours'},
    // {'page': DoctorPage(), 'key': 'doctors'},
    // 5: {'page': ComingSoonPage(), 'key': 'credit'},
  };
  void _showMaintenancePopup(BuildContext context) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: "Maintenance",
      barrierColor: Colors.black.withOpacity(0.45),
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (context, animation, secondaryAnimation) {
        return Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 26),
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withOpacity(0.96),
                    const Color(0xFFF3FFF8),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withOpacity(0.7),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.12),
                    blurRadius: 35,
                    spreadRadius: 2,
                    offset: const Offset(0, 18),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // PREMIUM FLOATING ICON
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: -6, end: 6),
                    duration: const Duration(seconds: 2),
                    curve: Curves.easeInOut,
                    builder: (context, value, child) {
                      return Transform.translate(
                        offset: Offset(0, value),
                        child: child,
                      );
                    },
                    onEnd: () {},
                    child: Container(
                      height: 92,
                      width: 92,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFF1D6C5C),
                            Color(0xFF38B68A),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF1D6C5C).withOpacity(0.35),
                            blurRadius: 30,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.rocket_launch_rounded,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
                  ),

                  const SizedBox(height: 28),

                  TweenAnimationBuilder<int>(
                    tween: IntTween(
                      begin: 0,
                      end: "Coming_Soon....!".length,
                    ),
                    duration: const Duration(milliseconds: 1800),
                    builder: (context, value, child) {
                      return Text(
                        tr("Coming_Soon....!").substring(0, value),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: Color(0xFF1D6C5C),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 24),

                  // PREMIUM RIGHT TEXT BUTTON
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                      ),
                      child: const Text(
                        "OK",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1D6C5C),
                          letterSpacing: 0.5,
                        ),
                      ).tr(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutBack,
            ),
            child: child,
          ),
        );
      },
    );
  }

  Future<void> _handleCategoryTap(int index) async {
    // Index 3 is either the Partner tile or, for farmer accounts, the
    // Govt Schemes tile — see _buildCategoriesGrid for how that's decided.
    if (index == 3) {
      if (UserSession.accountRole == UserSession.kRoleFarmer) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const GovtSchemesPage()),
        );
        return;
      }
      // Partner tile — resolve store scope, switch role, and reset
      // navigation straight to this account's Partner dashboard (Machine /
      // FPO-Agro / Delivery / KisanDesk Admin), based on user_category.
      await switchToPartnerMode(context);
      return;
    }

    final Category = _categoryMap[index];

    if (Category == null) return;
    final destinationPage = Category['page'] as Widget;
    final moduleKey = Category['key'] as String;

    // Machinery booking is always open to user_category "Farmer",
    // regardless of the server's module flag.
    final farmerMachinery =
        moduleKey == 'machinery' && _normalizedAccountCategory == 'farmer';

    if (moduleKey.isEmpty || farmerMachinery) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => destinationPage),
      );
      return;
    }
    final statusMap = await ModuleService().fetchModuleStatus();

    final isModuleActive = statusMap[moduleKey] ?? false;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (isModuleActive) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => destinationPage),
      );
    } else {
      _showMaintenancePopup(context);
    }
  }
}

/// A simple card for categories
