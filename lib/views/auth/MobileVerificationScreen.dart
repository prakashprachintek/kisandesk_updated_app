import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:mainproject1/src/core/constant/api_constants.dart';
import 'package:mainproject1/src/core/style/colors.dart';
import 'package:mainproject1/src/features/auth/view/signup_bottom_sheet.dart';
import 'package:mainproject1/src/shared/presentation/widgets/flutter_inappwebview.dart';
import '../services/api_config.dart';
import '../widgets/GradientAuthButton.dart';
import 'OTPVerificationScreen.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:mainproject1/src/shared/presentation/widgets/app_message_dialog.dart';

class MobileVerificationScreen extends StatefulWidget {
  @override
  _MobileVerificationScreenState createState() =>
      _MobileVerificationScreenState();
}

class _MobileVerificationScreenState extends State<MobileVerificationScreen> {
  final TextEditingController phoneController = TextEditingController();
  bool isLoading = false;
  bool isPhoneValid = false;
  String? phoneError;

  bool isValid10Digit(String phone) {
    // Check for 10 digits, starting with 6, 7, 8, or 9
    final regex = RegExp(r'^[6-9]\d{9}$');
    if (!regex.hasMatch(phone)) {
      phoneError = tr("error_invalid_phone");
      return false;
    }
    // Check for repetitive numbers (e.g., 1111111111, 0000000000)
    if (RegExp(r'^(\d)\1{9}$').hasMatch(phone)) {
      phoneError = tr("Invalid_phone_number._Try_a_different_number.");
      return false;
    }
    phoneError = null;
    return true;
  }

  Future<void> verifyPhoneNumber() async {
    final phone = phoneController.text.trim();

    if (!isValid10Digit(phone)) {
      showAppMessageDialog(context,
          message: phoneError ?? tr("Invalid_phone_number"), isError: true);
      return;
    }

    setState(() => isLoading = true);

    final url = Uri.parse("${KD.api}/admin/generate_otp");

    try {
      final response = await http.post(
        url,
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"phoneNumber": phone}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        if (data["status"] == "success") {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OTPVerificationScreen(phoneNumber: phone),
            ),
          );
        } else if (data["status"] == "failed") {
          try {
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20.0),
                  topRight: Radius.circular(20.0),
                ),
              ),
              builder: (_) => SignupBottomSheet(phone: phone),
            );
          } catch (e) {
            showAppMessageDialog(context,
                message: tr("Something_went_wrong._Try_again."),
                isError: true);
          }
        }
      } else {
        showAppMessageDialog(context,
            message:
                "${tr('Error')}: ${data["message"] ?? tr('Unknown')}",
            isError: true);
      }
    } catch (e) {
      showAppMessageDialog(context,
          message: tr("Network_error._Try_again."), isError: true);
    } finally {
      setState(() => isLoading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    phoneController.addListener(() {
      final phone = phoneController.text.trim();
      setState(() {
        isPhoneValid = isValid10Digit(phone);
        if (isPhoneValid) {
          FocusScope.of(context).unfocus();
        }
      });
    });
  }

  @override
  void dispose() {
    phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(
          tr("Mobile_Verification"),
          style: TextStyle(color: Colors.grey[700]),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: IconThemeData(color: Colors.grey[700]),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
            child: Column(
              children: [
                // The phone fills most of the animation's height, so it is
                // shown whole (contain) and clipped to its box so it can't
                // paint over the heading.
                ClipRect(
                  child: SizedBox(
                    width: 140,
                    height: 140,
                    child: Lottie.asset(
                      "assets/animations/phone.json",
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                SizedBox(height: 14),
                Text(
                  tr("phone_number_hint"),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1B5E20),
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  tr("We'll_send_an_OTP_to_verify_your_number_(+91)"),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                ),
                SizedBox(height: 14),
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  decoration: InputDecoration(
                    labelText: tr("phone_number"),
                    prefixIcon: Icon(Icons.phone, color: Colors.grey[700]),
                    fillColor: Colors.white,
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    errorText: phoneController.text.isNotEmpty && !isPhoneValid
                        ? phoneError
                        : null,
                    suffixIcon: isPhoneValid
                        ? Icon(Icons.check, color: Colors.green)
                        : null,
                  ),
                ),
                SizedBox(height: 12),
                GradientAuthButton(
                  text: isLoading ? tr("Checking...") : tr("Send_OTP"),
                  onTap: isLoading || !isPhoneValid
                      ? null
                      : () async {
                          await verifyPhoneNumber();
                        },
                  textStyle: TextStyle(
                    fontSize: 14,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  opacity: isLoading || !isPhoneValid ? 0.5 : 1.0,
                ),
                SizedBox(height: 5),
                // Terms and Conditions text
                Text.rich(
                  TextSpan(
                    text: "By_continuing,_you_agree_to_our_".tr(),
                    style: const TextStyle(fontSize: 13, color: Colors.black54),
                    children: [
                      TextSpan(
                        text: "Terms_&_Conditions".tr(),
                        style:  TextStyle(
                          color: AppColors.buttonPrimary,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                        recognizer: TapGestureRecognizer()..onTap = _openTerms,
                      ),
                      const TextSpan(text: " and "),
                      TextSpan(
                        text: "Privacy_Policy".tr(),
                        style: const TextStyle(
                          color: AppColors.buttonPrimary,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                        recognizer: TapGestureRecognizer()
                          ..onTap = () {
                            _openPrivacyPolicy();
                          },
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  final String termsUrl = "https://yourdomain.com/terms";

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
          url:ApiConstants.privacyPolicyURL,
          title: "Privacy Policy",
        ),
      ),
    );

  }

}