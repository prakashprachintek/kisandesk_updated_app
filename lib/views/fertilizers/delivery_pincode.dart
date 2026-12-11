import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'address_service.dart';
import 'fertilizer_ui.dart';

/// Delivery pincode a farmer gives before their first Agri Inputs order,
/// while they have no saved delivery address yet. Used to prefill the
/// first delivery address.
class DeliveryPincode {
  static const _key = 'fertilizer_delivery_pincode';

  static Future<String?> get() async {
    final v = (await SharedPreferences.getInstance()).getString(_key);
    return (v ?? '').isEmpty ? null : v;
  }

  static Future<void> set(String pincode) async =>
      (await SharedPreferences.getInstance()).setString(_key, pincode);

  /// True when the farmer has a delivery address or pincode — otherwise
  /// asks for the pincode once. False if they cancel.
  static Future<bool> ensure(BuildContext context) async {
    if ((await AddressService.getAddresses()).isNotEmpty) return true;
    if (await get() != null) return true;
    if (!context.mounted) return false;
    final pincode = await showDialog<String>(
      context: context,
      builder: (_) => const _PincodeDialog(),
    );
    if (pincode == null) return false;
    await set(pincode);
    return true;
  }
}

class _PincodeDialog extends StatefulWidget {
  const _PincodeDialog();

  @override
  State<_PincodeDialog> createState() => _PincodeDialogState();
}

class _PincodeDialogState extends State<_PincodeDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final v = _controller.text.trim();
    if (!RegExp(r'^[1-9]\d{5}$').hasMatch(v)) {
      setState(() => _error = 'Enter_valid_pincode'.tr());
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          const Icon(Icons.location_on, color: kFertilizerBrandColor),
          const SizedBox(width: 8),
          Expanded(child: Text('Enter_delivery_pincode'.tr())),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Delivery_pincode_hint'.tr(),
              style: const TextStyle(fontSize: 13, color: Colors.black54)),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'pincode'.tr(),
              errorText: _error,
              counterText: '',
              prefixIcon: const Icon(Icons.pin_drop_outlined),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel'.tr()),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: kFertilizerBrandColor,
            minimumSize: const Size(0, 40),
          ),
          child: Text('Continue'.tr()),
        ),
      ],
    );
  }
}
