import 'dart:async';
import 'package:easy_localization/easy_localization.dart';
import '../notification module/push_notification_service.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:http/http.dart' as http;
import 'package:mainproject1/src/features/auth/view/login_screen.dart';
import 'dart:convert';
import '../services/user_session.dart';
import '../services/api_config.dart';
import '../services/role_menu_service.dart';
import '../home/HomePage.dart';
import '../../src/shared/presentation/widgets/role_switch.dart';
import '../widgets/GradientAuthButton.dart';
import '../../src/shared/presentation/widgets/app_message_dialog.dart';
import 'package:pin_code_fields/pin_code_fields.dart';
import 'package:sms_autofill/sms_autofill.dart'; // For autofill

class OTPVerificationScreen extends StatefulWidget {
  final String phoneNumber;

  /// Role chosen during signup (Farmer/Partner radio) — only set for a
  /// brand-new registration. Null for an existing-user login, where the
  /// role should be whatever it already was (defaults to Farmer).
  final String? initialRole;

  const OTPVerificationScreen({
    Key? key,
    required this.phoneNumber,
    this.initialRole,
  }) : super(key: key);

  @override
  _OTPVerificationScreenState createState() => _OTPVerificationScreenState();
}

class _OTPVerificationScreenState extends State<OTPVerificationScreen>
    with CodeAutoFill {
  final TextEditingController otpController = TextEditingController();
  bool isLoading = false;
  bool isResendLoading = false;
  String? errorMessage;
  bool isOtpValid = false;
  int secondsRemaining = 30;
  bool resendEnabled = false;
  late Timer timer;
  String? _appSignature; // Store app signature

  @override
  void initState() {
    super.initState();
    startTimer();
    _initializeAutoFill();
  }

  void startTimer() {
    setState(() {
      secondsRemaining = 30;
      resendEnabled = false;
    });

    timer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (secondsRemaining == 0) {
        setState(() {
          resendEnabled = true;
        });
        timer.cancel();
      } else {
        setState(() {
          secondsRemaining--;
        });
      }
    });
  }

  Future<void> _initializeAutoFill() async {
    try {
      // Get app signature for SMS Retriever API
      _appSignature = await SmsAutoFill().getAppSignature;

      // Start listening for incoming SMS
      await SmsAutoFill().listenForCode();

      // Update UI when OTP is received
      listenForCode();
    } catch (e) {
      setState(() {
        errorMessage = tr("Failed_to_initialize_autofill._Enter_OTP_manually.");
      });
    }
  }

  @override
  void codeUpdated() {
    // Called when an OTP is detected from SMS
    if (code != null && code!.length == 4) {
      setState(() {
        otpController.text = code!;
        isOtpValid = true;
        errorMessage = null;
      });
      // Optionally auto-verify the OTP
      verifyOTP();
    }
  }

  Future<void> resendOTP() async {
    setState(() {
      isResendLoading = true;
      otpController.clear();
      errorMessage = null;
      isOtpValid = false;
    });

    final url = Uri.parse("${KD.api}/admin/generate_otp");

    try {
      final response = await http.post(
        url,
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"phoneNumber": widget.phoneNumber}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data["status"] == "success") {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr("OTP_resent_successfully"))),
        );
        startTimer();
        // Restart listening for new OTP
        await SmsAutoFill().listenForCode();
      } else {
        showAppMessageDialog(context,
            message: data["message"] ?? tr("Failed_to_resend_OTP"),
            isError: true);
      }
    } catch (e) {
      showAppMessageDialog(context,
          message: tr("Network_error._Try_again."), isError: true);
    } finally {
      setState(() => isResendLoading = false);
    }
  }

  Future<void> verifyOTP() async {
    final otp = otpController.text.trim();

    if (otp.length != 4 || !RegExp(r'^\d{4}$').hasMatch(otp)) {
      setState(() {
        errorMessage = tr("Please_enter_a_valid_OTP");
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    final url = Uri.parse("${KD.api}/admin/verify_otp");
    try {
      // FCM token for push notifications (booking requests / order
      // updates). Sent as "" if it couldn't be generated, so login isn't
      // blocked; onTokenRefresh syncs it later.
      final token = await PushNotificationService.getFcmToken();

      final response = await http.post(
        url,
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "phoneNumber": widget.phoneNumber,
          "otp": otp,
          "token": token ?? "",
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        if (data["status"] == "success") {
          await UserSession.setUser(data["result"]);
          if (widget.initialRole != null) {
            await UserSession.setRole(widget.initialRole!);
          }
          // Role-based home tiles (skipped for farmers; on failure the
          // home screen falls back to its built-in tiles).
          await RoleMenuService.refresh();
          if (!mounted) return;
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
              builder: (_) => UserSession.isPartnerMode
                  ? resolvePartnerDestination()
                  : HomePage(),
            ),
            (Route<dynamic> route) => false,
          );
        } else if (data["status"] == "failed") {
          setState(() {
            errorMessage = data["message"] == "Invalid OTP"
                ? tr("Please_enter_a_valid_OTP")
                : data["message"] ?? tr("OTP_verification_failed");
          });
        }
      } else {
        setState(() {
          errorMessage = tr("Server_error._Try_again.");
        });
      }
    } catch (e) {
      setState(() {
        errorMessage = tr("Network_error._Try_again.");
      });
    } finally {
      setState(() => isLoading = false);
    }
  }

  @override
  void dispose() {
    timer.cancel();
    cancel(); // Cancel SMS listener to prevent memory leaks
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          tr("OTP_Verification"),
          style: TextStyle(color: Colors.grey[700]),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: IconThemeData(color: Colors.grey[700]),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const SizedBox(height: 16),
                      Lottie.asset("assets/animations/lock.json",
                          width: 180, height: 180),
                      const SizedBox(height: 20),
                      Text(
                        tr("Enter_OTP"),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr("OTP sent to: ${widget.phoneNumber}"),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                      ),
                      const SizedBox(height: 20),
                      if (errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            errorMessage!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.red,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      PinCodeTextField(
                        appContext: context,
                        length: 4,
                        controller: otpController,
                        keyboardType: TextInputType.number,
                        showCursor: true, // Enable cursor for manual input
                        textStyle: TextStyle(fontSize: 20),
                        animationType: AnimationType.scale,
                        cursorColor: Colors.green.shade800,
                        onChanged: (value) {
                          setState(() {
                            isOtpValid = value.trim().length == 4 &&
                                RegExp(r'^\d{4}$').hasMatch(value.trim());
                            if (errorMessage != null) {
                              errorMessage = null;
                            }
                          });
                          if (isOtpValid) {
                            verifyOTP();
                          }
                        },
                        pinTheme: PinTheme(
                          shape: PinCodeFieldShape.box,
                          borderRadius: BorderRadius.circular(10),
                          fieldHeight: 55,
                          fieldWidth: 75,
                          activeFillColor: Colors.green.shade50,
                          selectedFillColor: Colors.green.shade100,
                          inactiveFillColor: Colors.grey.shade200,
                          activeColor: Colors.green,
                          selectedColor: Colors.green.shade800,
                          inactiveColor: Colors.white,
                        ),
                        animationDuration: const Duration(milliseconds: 250),
                        enableActiveFill: true,
                        autoDismissKeyboard: false, // Allow manual input
                        autoFocus: true, // Focus for iOS autofill suggestions
                      ),
                      const SizedBox(height: 20),
                      GradientAuthButton(
                        text: isLoading ? tr("Verifying...") : tr("Verify_OTP"),
                        onTap: isLoading || !isOtpValid ? null : verifyOTP,
                        textStyle: TextStyle(
                          fontSize: 14,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                        opacity: isLoading || !isOtpValid ? 0.5 : 1.0,
                      ),
                      const SizedBox(height: 0),
                      Padding(
                        padding: const EdgeInsets.only(top: 20.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => LoginScreen(),
                                  ),
                                );
                              },
                              child: Text(
                                tr("Wrong_number?_Go_back"),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: const Color.fromARGB(255, 32, 90, 40),
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            resendEnabled
                                ? TextButton(
                                    onPressed:
                                        isResendLoading ? null : resendOTP,
                                    child: Text(
                                      isResendLoading
                                          ? tr("Resending...")
                                          : tr("Resend_OTP"),
                                      style: TextStyle(
                                        color: Colors.blueAccent,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                  )
                                : Text(
                                    "${tr('Resend in')} 00:${secondsRemaining.toString().padLeft(2, '0')}",
                                    style: TextStyle(
                                        color: Colors.grey[600], fontSize: 14),
                                  ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
