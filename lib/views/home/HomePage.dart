import 'dart:convert';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
import 'package:mainproject1/views/home/list_my_machinery_page.dart';
// import 'package:mainproject1/views/laborers/List_of_labours.dart'; // Labours category temporarily disabled
import '../marketing/showroom_machines_page.dart';
import '../home/listmymachines.dart';
import '../partner/fpo_inventory_dashboard.dart';
import '../partner/fpo_sales_dashboard.dart';
import '../partner/fpo_credit_dashboard.dart';
import '../partner/dealer_products_pages.dart';
import '../partner/partner_ledger_page.dart';
import '../partner/partner_main_dashboard_page.dart';
import '../partner/partner_orders_page.dart';
import '../fertilizers/fertilizer_delivery_requests_screen.dart';
import 'package:mainproject1/views/home/upload_test_page.dart';
import 'package:mainproject1/views/home/user_test_page.dart';
import 'package:mainproject1/views/laborers/Labour_Booking.dart';
import 'package:mainproject1/views/marketplace/Postdetailspage.dart';
import 'package:mainproject1/views/notification%20module/allNotification.dart';
import 'package:mainproject1/views/services/image_caching.dart';
import '../fertilizers/fertilizer_list_screen.dart';
import '../reels/reels_page.dart';
import '../reels/reels_listing_page.dart';
import '../other/AddMeAsLabour_page.dart';
import '../other/add_page.dart';
import '../other/coming.dart';
import 'package:mainproject1/views/marketplace/Market_page.dart';
// Adjust these imports for your actual file structure
import '../other/privacyPolicyPage.dart';
import '../other/termsNconditionsPage.dart';

import 'package:http/http.dart' as http;
import '../other/welcome.dart';
import '../profile/personalDetailsPage.dart';

import '../mandi/mandiRates.dart';
import '../services/api_config.dart';
import '../services/support_page.dart';
import '../services/user_session.dart';

import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../mandi/mandiService.dart';
// import '../doctor/doctor_page.dart'; // Doctors category temporarily disabled
import '../machinery/machinery_rent_page.dart';
import 'package:get/get.dart' hide Trans;
import '../notification module/push_notification_service.dart';

/// One entry in the home category grid — an image asset, a network image,
/// or a Material icon (used for categories without a dedicated image
/// asset). [onTap] is optional: when null, _buildCategoriesGrid falls back
/// to the legacy index-based _handleCategoryTap (the farmer tile set);
/// the Partner-category tile sets (Dealer/Retailer/Delivery/Machine
/// partner) each supply their own so tapping doesn't depend on position.
class _CategoryDef {
  final String? imagePath;
  final String? networkImageUrl;
  final IconData? icon;
  final String label;
  final VoidCallback? onTap;

  const _CategoryDef({
    this.imagePath,
    this.networkImageUrl,
    this.icon,
    required this.label,
    this.onTap,
  }) : assert(imagePath != null || networkImageUrl != null || icon != null);
}

class _CategoryCard extends StatelessWidget {
  final String? imageUrl;
  final String? networkImageUrl;
  final IconData? iconData;
  final String label;
  final VoidCallback onTap;

  const _CategoryCard({
    Key? key,
    this.imageUrl,
    this.networkImageUrl,
    this.iconData,
    required this.label,
    required this.onTap,
  })  : assert(imageUrl != null || networkImageUrl != null || iconData != null),
        super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: 8), // reduces width a bit
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Colors.white, Color(0xFFC8E6C9)]),
          borderRadius: BorderRadius.circular(15), // Card still 15
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              spreadRadius: 1,
              blurRadius: 5,
              offset: Offset(3, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // top image
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.all(4.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                      10), // <-- CHANGED: Was 15. Now 8 = less round edge like your screenshot
                  child: imageUrl != null
                      ? imageUrl!.endsWith('.svg')
                          ? SvgPicture.asset(
                              imageUrl!,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: 110,
                            )
                          : Image.asset(
                              imageUrl!,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: 110,
                            )
                      : networkImageUrl != null
                          ? CachedImageWidget(
                              imageUrl: networkImageUrl!,
                              width: double.infinity,
                              height: 110,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: double.infinity,
                              height: 110,
                              color: const Color(0xFFC8E6C9),
                              child: Icon(iconData,
                                  size: 52, color: const Color(0xFF1B5E20)),
                            ),
                ),
              ),
            ),
            // label - CENTERED
            Expanded(
              flex: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                alignment: Alignment.center, // <-- KEPT CENTER
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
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

class MarketPost {
  final String title;
  final String price;
  final String imageUrl;
  final String location;
  final String description;
  final String review;
  final String FarmerName;
  final String phone;

  MarketPost({
    required this.title,
    required this.price,
    required this.imageUrl,
    required this.location,
    required this.description,
    required this.review,
    required this.FarmerName,
    required this.phone,
  });

  factory MarketPost.fromJson(Map<String, dynamic> json) {
    var farmer =
        (json['farmerDetails'] != null && json['farmerDetails'].isNotEmpty)
            ? json['farmerDetails'][0]
            : null;

    String imageUrl =
        json['post_url'] ?? 'assets/market1.webp'; // Use post_url with fallback
    return MarketPost(
      title: json['post_name'] ?? 'No Title',
      price: (json['price'] ?? '0').toString(),
      imageUrl: imageUrl,
      location: json['village'] ?? 'Unknown',
      description: json['description'] ?? 'No description',
      review: json['review'] ?? 'N/A',
      FarmerName: farmer != null ? farmer['full_name'] ?? 'N/A' : 'N/A',
      phone: farmer != null ? farmer['phone'] ?? 'N/A' : 'N/A',
    );
  }
}

/// A placeholder cart page if you don't have one
Future<List<MarketPost>> fetchMarketPosts() async {
  try {
    final url = '${KD.api}/admin/getAll_market_post';

    print("========== MARKET API ==========");
    print("KD.api => ${KD.api}");
    print("FULL URL => $url");

    final response = await http.post(Uri.parse(url));

    print("STATUS CODE => ${response.statusCode}");
    print("RESPONSE BODY => ${response.body}");
    print("================================");
    //final response =
    // await http.post(Uri.parse('${KD.api}/admin/getAll_market_post'));

    if (response.statusCode == 200) {
      final Map<String, dynamic> json = jsonDecode(response.body);
      final List<dynamic> results = json['results'];
      return results.map((item) => MarketPost.fromJson(item)).toList();
    } else {
      print('API Error: ${response.statusCode}');
      throw Exception('Failed_to_load_market_posts');
    }
  } catch (e) {
    print('Exception while fetching : $e');
    throw e;
  }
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
  Future<List<MarketPost>>? marketPostsFuture;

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

    marketPostsFuture = fetchMarketPosts();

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

      PushNotificationService.showRequestPopup(context, data);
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

      debugPrint("Wallet fetch error: $e");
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
      print(tr("Error fetching location: $e"));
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
                  trailing: Text(
                    isWalletLoading
                        ? tr('Loading...')
                        : '${tr('Wallet_Balance')}: ₹${walletBalance.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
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
              child: SingleChildScrollView(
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
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                            color: Colors.white, fontSize: 8),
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
                                    final isSelected = (value == 'English' &&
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
                                                size: 16, color: Colors.green),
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
                                      await context.setLocale(selectedLocale);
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
                                      Navigator.of(context).pushAndRemoveUntil(
                                        MaterialPageRoute(
                                            builder: (_) => HomePage()),
                                        (route) => false,
                                      );
                                    }
                                  },
                                ),
                              ),
                              /*
                            IconButton(
                              icon: Icon(Icons.favorite_border,
                                  color: Colors.white),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) =>
                                          FavoritePage(favoriteItems: [])),
                                );
                              },
                            ),
                            */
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
                                              color: Colors.white, width: 1),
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

                    // (c) White container for "body" layout
                    Container(
                      // White background with top corners
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(24),
                          topRight: Radius.circular(24),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            // // 0) Mandi Rates Carousel
                            // _buildMandiRatesCarousel(),
                            // SizedBox(height: 16),

                            // 1) Carousel (Farmer accounts only)
                            if (_isFarmerCategory) ...[
                              _buildCarouselSlideshow(),
                              SizedBox(height: 16),
                            ],

                            // 2) Categories / Dashboard
                            _buildCategoriesSection(),
                            // 3) Latest Posts
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  tr('Latest_Posts'),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (context) => MarketPage()),
                                    );
                                  },
                                  child: Text(
                                    'See_More'.tr(),
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.blue,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            //SizedBox(height: 8),
                            FutureBuilder<List<MarketPost>>(
                              future: marketPostsFuture,
                              builder: (context, snapshot) {
                                if (snapshot.connectionState ==
                                    ConnectionState.waiting) {
                                  return Center(
                                      child: CircularProgressIndicator());
                                } else if (snapshot.hasError) {
                                  return Center(
                                      child: Text('Failed_to_load_market_posts')
                                          .tr());
                                } else if (!snapshot.hasData ||
                                    snapshot.data!.isEmpty) {
                                  return Center(
                                      child: Text('No_market_posts_available.')
                                          .tr());
                                }

                                final posts = snapshot.data!.take(3).toList();

                                return ListView.builder(
                                  shrinkWrap: true,
                                  physics: NeverScrollableScrollPhysics(),
                                  itemCount: posts.length,
                                  itemBuilder: (context, index) {
                                    final post = posts[index];
                                    return Container(
                                      margin: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [
                                            Colors.white,
                                            Color(0xFFC8E6C9),
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(
                                            16), // 🔥 ROUND CORNERS
                                        boxShadow: [
                                          BoxShadow(
                                            color:
                                                Colors.black.withOpacity(0.1),
                                            blurRadius: 6,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                            16), // 🔥 IMPORTANT
                                        child: ListTile(
                                          leading: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                                10), // image round
                                            child: CachedImageWidget(
                                              imageUrl: post.imageUrl,
                                              fit: BoxFit.cover,
                                              width: 60,
                                              height: 60,
                                            ),
                                          ),
                                          title: Text(post.title),
                                          subtitle: Text(
                                              '₹${post.price} • ${post.location}'),
                                          onTap: () {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    Postdetailspage(
                                                  name: post.title,
                                                  price: post.price,
                                                  imagePath: post.imageUrl,
                                                  location: post.location,
                                                  description: post.description,
                                                  review: post.review,
                                                  FarmerName: post.FarmerName,
                                                  Phone: post.phone,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            )

                            //SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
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
                  //color: Colors.white,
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
      _kPartnerTileCategories.contains(_normalizedAccountCategory);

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
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ),
          SizedBox(height: 8),
        ],
        _buildCategoriesGrid(),
        SizedBox(height: 16),
      ],
    );
  }

  /// A Dealer/Retailer tile that resolves the store scope, then opens [page].
  _CategoryDef _partnerTile(String imagePath, String label, Widget page) {
    return _CategoryDef(
      imagePath: imagePath,
      label: label,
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
  List<_CategoryDef>? _buildPartnerCategoryTiles(String category) {
    if (category == 'dealer') {
      return [
        _partnerTile(
          'assets/dashboard/incoming_orders.svg',
          tr('Incoming_Orders'),
          const PartnerOrdersPage(incoming: true),
        ),
        _partnerTile(
          'assets/dashboard/main_dashboard.svg',
          tr('Main_Dashboard'),
          const PartnerMainDashboardPage(),
        ),
        _partnerTile(
          'assets/dashboard/order_ledger.svg',
          tr('Order_Ledger'),
          const PartnerLedgerPage(direction: 'sale'),
        ),
        _partnerTile(
          'assets/dashboard/product_catalog.svg',
          tr('Product_Catalog'),
          const DealerCatalogPage(),
        ),
        _partnerTile(
          'assets/dashboard/inventory_dashboard.svg',
          tr('Inventory_Dashboard'),
          const DealerInventoryPage(),
        ),
        _partnerTile(
          'assets/dashboard/sales_dashboard.svg',
          tr('Sales_Dashboard'),
          const FpoSalesDashboard(),
        ),
        _partnerTile(
          'assets/dashboard/credit_dashboard.svg',
          tr('Credit_Dashboard'),
          const FpoCreditDashboard(),
        ),
      ];
    }
    if (category == 'retailer') {
      return [
        _partnerTile(
          'assets/dashboard/inventory_dashboard.svg',
          tr('Inventory_Dashboard'),
          const FpoInventoryDashboard(),
        ),
        _partnerTile(
          'assets/dashboard/sales_dashboard.svg',
          tr('Sales_Dashboard'),
          const FpoSalesDashboard(),
        ),
        _partnerTile(
          'assets/dashboard/credit_dashboard.svg',
          tr('Credit_Dashboard'),
          const FpoCreditDashboard(),
        ),
        if (UserSession.isExternalRetailer) ...[
          _partnerTile(
            'assets/dashboard/preorder.svg',
            tr('Preorder'),
            const PartnerOrdersPage(),
          ),
          _partnerTile(
            'assets/dashboard/order_ledger.svg',
            tr('Order_Ledger'),
            const PartnerLedgerPage(direction: 'purchase'),
          ),
          _partnerTile(
            'assets/dashboard/main_dashboard.svg',
            tr('Main_Dashboard'),
            const PartnerMainDashboardPage(),
          ),
        ],
      ];
    }
    if (category == 'delivery') {
      return [
        _CategoryDef(
          imagePath: 'assets/Transportm.png',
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
          imagePath: 'assets/machinerynew.png',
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
              imagePath: 'assets/fertilizersnew.png', label: tr('Fertilizers')),
          _CategoryDef(
              imagePath: 'assets/machinerynew.png', label: tr('Machinery')),
          _CategoryDef(
            imagePath: 'assets/market_tile.png',
            label: tr('Market'),
          ),
          // Farmer accounts (per `verify_otp`'s `result.role`) don't get
          // the Partner tile — they see a "Govt Schemes" placeholder
          // instead. Everyone else keeps the Partner tile, which opens
          // the Partner module (Machine Rental / Agro-FPO), the exact
          // same destination as tapping "Partner" in the app-bar switch.
          if (UserSession.accountRole == UserSession.kRoleFarmer)
            _CategoryDef(
                imagePath: 'assets/govtschemes.png', label: tr('Govt Schemes'))
          else
            _CategoryDef(imagePath: 'assets/partner.PNG', label: tr('Partner')),
        ];

    return LayoutBuilder(
      // <-- ADDED: to get screen width
      builder: (context, constraints) {
        double cardWidth = (constraints.maxWidth - 20 - 10) /
            2; // screen - padding - spacing / 2
        return GridView.builder(
          shrinkWrap: true,
          physics: NeverScrollableScrollPhysics(),
          itemCount: categories.length,
          padding: const EdgeInsets.symmetric(
              horizontal: 10), // <-- CHANGED: 10 each side
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10.0,
            mainAxisSpacing: 10.0,
            childAspectRatio: cardWidth / (cardWidth * 1.15),
          ),
          itemBuilder: (context, index) {
            final category = categories[index];
            return _CategoryCard(
              imageUrl: category.imagePath,
              networkImageUrl: category.networkImageUrl,
              iconData: category.icon,
              label: category.label,
              onTap: category.onTap ?? () => _handleCategoryTap(index),
            );
          },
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

                  // TYPING TEXT EFFECT
                  //rfinal localizedText = tr("Coming_Soon");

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
        // Govt Schemes — not built yet, just show the coming-soon page.
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => ComingSoonPage()),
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

    if (moduleKey.isEmpty) {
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

/* if (index == 0) {
      Navigator.push(context,
          MaterialPageRoute(builder: (context) => LabourBookingPage()));
      //userData: widget.userData ?? {}, phoneNumber: "")));
    } else if (index == 1) {
      Navigator.push(context,
          MaterialPageRoute(builder: (context) => MachineryRentPage()));
    } else if (index == 2) {
      Navigator.push(
          context, MaterialPageRoute(builder: (context) => ComingSoonPage()));
    } else if (index == 3) {
      Navigator.push(
          context, MaterialPageRoute(builder: (context) => DoctorPage()));
    } else if (index == 4) {
      Navigator.push(
          context, MaterialPageRoute(builder: (context) => ComingSoonPage()));
    } else if (index == 5) {
      Navigator.push(
          context, MaterialPageRoute(builder: (context) => ComingSoonPage()));
    }
  }*/

/// A simple card for categories
/*class _CategoryCard extends StatelessWidget {
  final String imageUrl;
  final String label;
  final VoidCallback onTap;

  const _CategoryCard({
    Key? key,
    required this.imageUrl,
    required this.label,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 280,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              spreadRadius: 1,
              blurRadius: 5,
              offset: Offset(3, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // top image
            Expanded(
              flex: 7,
              child: Padding(
                padding: const EdgeInsets.all(3.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Image.asset(
                    imageUrl,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
              ),
            ),
            // label
            Expanded(
              flex: 3,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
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

class MarketPost {
  final String title;
  final String price;
  final String imageUrl;
  final String location;
  final String description;
  final String review;
  final String FarmerName;
  final String phone;

  MarketPost({
    required this.title,
    required this.price,
    required this.imageUrl,
    required this.location,
    required this.description,
    required this.review,
    required this.FarmerName,
    required this.phone,
  });

  factory MarketPost.fromJson(Map<String, dynamic> json) {
    var farmer =
        (json['farmerDetails'] != null && json['farmerDetails'].isNotEmpty)
            ? json['farmerDetails'][0]
            : null;

    String imageUrl =
        json['post_url'] ?? 'assets/market1.webp'; // Use post_url with fallback
    return MarketPost(
      title: json['post_name'] ?? 'No Title',
      price: (json['price'] ?? '0').toString(),
      imageUrl: imageUrl,
      location: json['village'] ?? 'Unknown',
      description: json['description'] ?? 'No description',
      review: json['review'] ?? 'N/A',
      FarmerName: farmer != null ? farmer['full_name'] ?? 'N/A' : 'N/A',
      phone: farmer != null ? farmer['phone'] ?? 'N/A' : 'N/A',
    );
  }
}*/
