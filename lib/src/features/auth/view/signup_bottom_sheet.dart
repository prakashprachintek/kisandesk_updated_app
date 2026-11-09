import 'dart:async';
import 'dart:convert';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:easy_localization/easy_localization.dart';
import 'package:mainproject1/src/core/style/colors.dart';
import 'package:mainproject1/src/features/auth/view_model/login_controller.dart';
import 'package:mainproject1/src/shared/presentation/widgets/custom_text_field.dart';
import 'package:mainproject1/src/shared/presentation/widgets/app_message_dialog.dart';
import 'package:mainproject1/views/auth/OTPVerificationScreen.dart';
import 'package:mainproject1/views/services/api_config.dart';
import 'package:mainproject1/views/services/user_session.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

/// Finds the entry in [options] matching [value] ignoring case/whitespace,
/// returning the exact string from [options] (needed so it matches a
/// DropdownButtonFormField item by value) — falls back to null if no match.
String? _matchIgnoringCase(List<String> options, String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final normalized = value.trim().toLowerCase();
  for (final option in options) {
    if (option.trim().toLowerCase() == normalized) return option;
  }
  return null;
}

class SignupBottomSheet extends StatefulWidget {
  final String phone;
  const SignupBottomSheet({Key? key, required this.phone}) : super(key: key);

  @override
  State<SignupBottomSheet> createState() => _SignupBottomSheetState();
}

class _SignupBottomSheetState extends State<SignupBottomSheet> {
  final controller = Get.find<LoginController>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _pincodeController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool hasSubmitted = false;
  bool isSubmitting = false;
  bool isLoadingPincode = false;
  bool isLoadingLocationDetails = false;

  // Farmer/Partner role selection.

  // District/Taluka/Village — no longer collected from the user; instead
  // silently auto-detected from the pincode in the background and sent
  // along with the signup payload as a best-effort value.
  String? _selectedDistrict;
  String? _selectedTaluk;
  String? _selectedVillage;
  List<String> _districts = [];
  Map<String, List<dynamic>> _talukasMap = {};
  Map<String, List<dynamic>> _villagesMap = {};
  bool _locationDataLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadLocationData();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showLocationPermissionDialog();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pincodeController.dispose();
    super.dispose();
  }

  Future<void> _loadLocationData() async {
    try {
      final String jsonString =
          await rootBundle.loadString('assets/loadLocation_data.json');
      final Map<String, dynamic> locationData = json.decode(jsonString);

      _talukasMap = Map.from(locationData['talukas'] as Map);
      _villagesMap = Map.from(locationData['villages'] as Map);

      _talukasMap.forEach((key, value) {
        value.sort((a, b) =>
            a.toString().toLowerCase().compareTo(b.toString().toLowerCase()));
      });
      _villagesMap.forEach((key, value) {
        value.sort((a, b) =>
            a.toString().toLowerCase().compareTo(b.toString().toLowerCase()));
      });

      _districts =
          List<String>.from(locationData['districts']['Karnataka'] ?? []);
      _districts.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

      if (mounted) setState(() => _locationDataLoaded = true);
    } catch (e) {
      debugPrint('Failed to load location data: $e');
    }
  }

  // Location permission dialog — mandatory choice between "detect for me"
  // and "I'll enter it myself", so a user who doesn't want to grant
  // location access isn't stuck.
  Future<void> _showLocationPermissionDialog() async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.buttonPrimary.withOpacity(0.2),
                        AppColors.buttonPrimary.withOpacity(0.05),
                      ],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.my_location_rounded,
                    size: 45,
                    color: AppColors.buttonPrimary,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  tr("Location_Required"),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  tr("Turn_on_location_to_auto_detect_pincode"),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: Colors.grey[700], height: 1.4),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.buttonPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    onPressed: () async {
                      Navigator.of(dialogContext).pop();
                      await _getUserPincode(accuracy: LocationAccuracy.high);
                    },
                    child: Text(
                      tr("Enable_Location"),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      side: BorderSide(color: AppColors.buttonPrimary, width: 1.5),
                    ),
                    onPressed: () async {
                      Navigator.of(dialogContext).pop();
                      await _getUserPincode(accuracy: LocationAccuracy.low);
                    },
                    child: Text(
                      tr("Only_This_Time"),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.buttonPrimary),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                // Always-available escape hatch — no one gets stuck unable
                // to reach the form just because they don't want to share
                // location.
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(
                    tr("Ill_enter_pincode_manually"),
                    style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _getUserPincode({required LocationAccuracy accuracy}) async {
    setState(() => isLoadingPincode = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        if (mounted) {
          await Geolocator.openLocationSettings();
          await Future.delayed(const Duration(milliseconds: 500));
          serviceEnabled = await Geolocator.isLocationServiceEnabled();

          if (!serviceEnabled) {
            if (mounted) {
              showAppMessageDialog(context,
                  message: tr("Location_off_enter_pincode_manually"),
                  isError: true);
            }
            setState(() => isLoadingPincode = false);
            return;
          }
        }
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            showAppMessageDialog(context,
                message: tr("Location_permission_denied_enter_manually"),
                isError: true);
          }
          setState(() => isLoadingPincode = false);
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tr("Please_enable_location_from_settings")),
              action: SnackBarAction(
                label: tr("Settings"),
                onPressed: () => Geolocator.openAppSettings(),
              ),
            ),
          );
        }
        setState(() => isLoadingPincode = false);
        return;
      }

      // A hard timeout so a slow/stuck GPS fix can't leave the user staring
      // at a spinner forever — falls through to manual entry instead.
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: accuracy,
        timeLimit: const Duration(seconds: 12),
      );

      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isNotEmpty && mounted) {
        String? pincode = placemarks.first.postalCode;
        if (pincode != null && pincode.isNotEmpty) {
          setState(() {
            _pincodeController.text = pincode;
            isLoadingPincode = false;
          });
          await _lookupPincodeLocation(pincode);
        } else {
          setState(() => isLoadingPincode = false);
          if (mounted) {
            showAppMessageDialog(context,
                message: tr("Could_not_detect_pincode_enter_manually"),
                isError: true);
          }
        }
      }
    } on TimeoutException {
      if (mounted) {
        setState(() => isLoadingPincode = false);
        showAppMessageDialog(context,
            message: tr("Location_took_too_long_enter_manually"),
            isError: true);
      }
    } catch (e) {
      debugPrint("Error getting pincode: $e");
      if (mounted) {
        setState(() => isLoadingPincode = false);
        showAppMessageDialog(context,
            message: tr("Something_went_wrong_enter_pincode_manually"),
            isError: true);
      }
    }
  }

  /// Looks up state/district/taluka/village for a 6-digit pincode via
  /// India Post's public pincode API, then matches the result against the
  /// app's static location list (case-insensitively) so the dropdowns
  /// prefill — but everything stays editable in case of a mismatch.
  Future<void> _lookupPincodeLocation(String pincode) async {
    if (pincode.length != 6 || !_locationDataLoaded) return;

    setState(() => isLoadingLocationDetails = true);
    try {
      final response = await http
          .get(Uri.parse('https://api.postalpincode.in/pincode/$pincode'))
          .timeout(const Duration(seconds: 8));

      final List<dynamic> decoded = jsonDecode(response.body);
      if (decoded.isEmpty || decoded.first['Status'] != 'Success') {
        setState(() => isLoadingLocationDetails = false);
        return;
      }

      final List<dynamic> postOffices = decoded.first['PostOffice'] ?? [];
      if (postOffices.isEmpty) {
        setState(() => isLoadingLocationDetails = false);
        return;
      }

      final first = postOffices.first as Map<String, dynamic>;
      final district = _matchIgnoringCase(_districts, first['District'] as String?);

      String? taluk;
      if (district != null) {
        final taluks = List<String>.from(_talukasMap[district] ?? []);
        taluk = _matchIgnoringCase(taluks, first['Block'] as String?);
      }

      String? village;
      if (taluk != null) {
        final villages = List<String>.from(_villagesMap[taluk] ?? []);
        // Try every returned post office name against the village list —
        // a pincode can span several villages, any match is a good prefill.
        for (final po in postOffices) {
          village = _matchIgnoringCase(villages, po['Name'] as String?);
          if (village != null) break;
        }
      }

      if (!mounted) return;
      setState(() {
        _selectedDistrict = district;
        _selectedTaluk = taluk;
        _selectedVillage = village;
        isLoadingLocationDetails = false;
      });
    } catch (e) {
      debugPrint('Pincode lookup failed: $e');
      if (mounted) setState(() => isLoadingLocationDetails = false);
    }
  }

  Future<void> _submitForm() async {
    setState(() => hasSubmitted = true);

    if (_formKey.currentState!.validate()) {
      setState(() => isSubmitting = true);

      try {
        final userInsertUrl = Uri.parse("${KD.api}/user/insert_user");
        final response = await http.post(
          userInsertUrl,
          headers: {"Content-Type": "application/json"},
          body: jsonEncode({
            "phoneNumber": widget.phone,
            "fullName": _nameController.text.trim(),
            "district": _selectedDistrict ?? "",
            "taluka": _selectedTaluk ?? "",
            "village": _selectedVillage ?? "",
            "pincode": _pincodeController.text.trim(),
            "state": "Karnataka",
            "userType": UserSession.kRoleFarmer,
          }),
        );

        final data = jsonDecode(response.body);

        if (response.statusCode == 200 && data["status"] == "success") {
          final generateOtpUrl = Uri.parse("${KD.api}/admin/generate_otp");
          final otpResponse = await http.post(
            generateOtpUrl,
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({"phoneNumber": widget.phone}),
          );

          final otpData = jsonDecode(otpResponse.body);

          if (otpResponse.statusCode == 200 && otpData["status"] == "success") {
            if (mounted) {
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(tr("Sign_Up_Initiated_Successfully"))),
              );
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => OTPVerificationScreen(
                    phoneNumber: widget.phone,
                    initialRole: UserSession.kRoleFarmer,
                  ),
                ),
              );
            }
          } else {
            showAppMessageDialog(context,
                message: otpData["message"] ?? tr("Failed_to_generate_OTP"),
                isError: true);
          }
        } else {
          showAppMessageDialog(context,
              message: data["message"] ?? tr("Registration_failed"),
              isError: true);
        }
      } catch (e) {
        if (mounted) {
          showAppMessageDialog(context,
              message: "${tr('Error')}: $e", isError: true);
        }
      } finally {
        if (mounted) setState(() => isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Container(
                width: 50,
                height: 5,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              tr("Sign_Up"),
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        CustomTextField(
                          label: tr("Mobile_Number"),
                          readOnly: true,
                          controller: TextEditingController(text: widget.phone),
                          keyboardType: TextInputType.phone,
                        ),
                        const SizedBox(height: 12),
                        CustomTextField(
                          controller: _nameController,
                          label: tr("full_name"),
                          keyboardType: TextInputType.name,
                          hint: "Eg: Ram Kumar",
                          validator: (value) => value == null || value.trim().isEmpty
                              ? tr("please_enter_full_name")
                              : null,
                          onChanged: (value) {
                            if (hasSubmitted) {
                              _formKey.currentState!.validate();
                              setState(() {});
                            }
                          },
                        ),
                        const SizedBox(height: 16),

                        // ---------- Pincode ----------
                        Stack(
                          alignment: Alignment.centerRight,
                          children: [
                            CustomTextField(
                              controller: _pincodeController,
                              fieldType: TextFieldType.pinCode,
                              keyboardType: TextInputType.number,
                              label: tr("pincode"),
                              hint: isLoadingPincode ? tr("Fetching_location...") : "Eg: 568038",
                              readOnly: isLoadingPincode,
                              validator: (value) {
                                if (value == null || value.trim().isEmpty) {
                                  return tr("please_enter_pincode");
                                }
                                if (value.length != 6) {
                                  return tr("pincode_must_be_6_digits");
                                }
                                return null;
                              },
                              onChanged: (value) {
                                if (hasSubmitted) _formKey.currentState!.validate();
                                if (value.length == 6) {
                                  _lookupPincodeLocation(value);
                                }
                              },
                            ),
                            if (isLoadingPincode || isLoadingLocationDetails)
                              const Padding(
                                padding: EdgeInsets.only(right: 12),
                                child: SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 4, left: 4),
                          child: Text(
                            tr("Detected_automatically_edit_if_needed"),
                            style: TextStyle(fontSize: 11.5, color: Colors.grey[600]),
                          ),
                        ),
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 40.0),
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      children: [
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 50),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: isSubmitting || isLoadingPincode ? null : _submitForm,
                          child: isSubmitting
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(tr("submit")),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: Text.rich(
                            TextSpan(
                              text: tr("By_continuing,_you_agree_to_our_"),
                              style: const TextStyle(fontSize: 13, color: Colors.black54),
                              children: [
                                TextSpan(
                                  text: tr("Terms_&_Conditions"),
                                  style: const TextStyle(
                                    color: AppColors.buttonPrimary,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.underline,
                                  ),
                                  recognizer: TapGestureRecognizer()..onTap = controller.openTerms,
                                ),
                                const TextSpan(text: " and "),
                                TextSpan(
                                  text: tr("Privacy_Policy"),
                                  style: const TextStyle(
                                    color: AppColors.buttonPrimary,
                                    fontWeight: FontWeight.w600,
                                    decoration: TextDecoration.underline,
                                  ),
                                  recognizer: TapGestureRecognizer()..onTap = controller.openPrivacyPolicy,
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
