import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mainproject1/views/services/user_session.dart';

import 'fpo_agro_partner_home_page.dart';

InputDecoration _fieldDecoration(String label) {
  return InputDecoration(
    labelText: label,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: Colors.grey.shade400),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: kFpoBrandColor, width: 2),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  );
}

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Popup collecting a self-service Agro/FPO partner registration: name,
/// FPO/Agro name, contact number, optional email, and address. Pops with
/// the collected data on submit (for the caller to store locally and show
/// a confirmation), or null on cancel.
///
/// There is no backend endpoint yet for this registration — see the TODO
/// in `_submit` below. This dialog only validates and hands back the data;
/// wiring an actual API call is left for once that endpoint exists.
class FpoRegistrationDialog extends StatefulWidget {
  const FpoRegistrationDialog({super.key});

  @override
  State<FpoRegistrationDialog> createState() => _FpoRegistrationDialogState();
}

class _FpoRegistrationDialogState extends State<FpoRegistrationDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(
      text: (UserSession.user?['full_name'] ?? '').toString());
  final _fpoNameController = TextEditingController();
  late final _phoneController = TextEditingController(
      text: (UserSession.user?['phone'] ?? '').toString());
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _fpoNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final data = {
      'name': _nameController.text.trim(),
      'fpoName': _fpoNameController.text.trim(),
      'phone': _phoneController.text.trim(),
      'email': _emailController.text.trim(),
      'address': _addressController.text.trim(),
    };

    // TODO: No backend endpoint exists yet for FPO/Agro self-registration.
    // Once one is added, POST `data` here instead of just handing it back
    // to the caller to store locally (see UserSession.fpoRegistrationDraft
    // and FpoRegistrationPendingPage).
    await Future<void>.delayed(const Duration(milliseconds: 300));

    if (!mounted) return;
    Navigator.of(context).pop(data);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(tr('Agro_FPO_Partner_Tile')),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: _fieldDecoration(tr('FPO_Registration_Name')),
                textCapitalization: TextCapitalization.words,
                validator: (v) => v == null || v.trim().isEmpty
                    ? tr('This_field_is_required')
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _fpoNameController,
                decoration: _fieldDecoration(tr('FPO_Registration_FPO_Name')),
                textCapitalization: TextCapitalization.words,
                validator: (v) => v == null || v.trim().isEmpty
                    ? tr('This_field_is_required')
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phoneController,
                decoration: _fieldDecoration(tr('FPO_Registration_Phone')),
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                validator: (v) => v == null || v.trim().length != 10
                    ? tr('phone_number_must_be_10_digits')
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _emailController,
                decoration: _fieldDecoration(tr('FPO_Registration_Email')),
                keyboardType: TextInputType.emailAddress,
                validator: (v) {
                  final email = (v ?? '').trim();
                  if (email.isEmpty) return null;
                  return _emailPattern.hasMatch(email)
                      ? null
                      : tr('Please_enter_a_valid_email');
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _addressController,
                decoration: _fieldDecoration(tr('FPO_Registration_Address')),
                textCapitalization: TextCapitalization.sentences,
                maxLines: 3,
                validator: (v) => v == null || v.trim().isEmpty
                    ? tr('This_field_is_required')
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: Text(tr('Cancel')),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _submit,
          style: ElevatedButton.styleFrom(backgroundColor: kFpoBrandColor),
          child: _isSubmitting
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : Text(tr('submit'), style: const TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
