// lib/screens/add_address_screen.dart
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'address_model.dart';
import 'address_service.dart';
import 'delivery_pincode.dart';
import 'fertilizer_ui.dart';

class AddAddressScreen extends StatefulWidget {
  final Address? existingAddress;

  const AddAddressScreen({Key? key, this.existingAddress}) : super(key: key);

  @override
  State<AddAddressScreen> createState() => _AddAddressScreenState();
}

class _AddAddressScreenState extends State<AddAddressScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _houseController;
  late TextEditingController _villageController;
  late TextEditingController _pincodeController;

  // State → District → Taluka, from the same bundled list sign-up uses.
  String? _state;
  String? _district;
  String? _taluka;
  List<String> _states = [];
  Map<String, List<String>> _districts = {};
  Map<String, List<String>> _talukas = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existingAddress?.fullName ?? '');
    _phoneController = TextEditingController(text: widget.existingAddress?.phone ?? '');
    _houseController = TextEditingController(text: widget.existingAddress?.houseDetails ?? '');
    _villageController = TextEditingController(text: widget.existingAddress?.village ?? '');
    String? orNull(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();
    _state = orNull(widget.existingAddress?.state);
    _district = orNull(widget.existingAddress?.district);
    _taluka = orNull(widget.existingAddress?.taluka);
    _loadLocations();
    _pincodeController = TextEditingController(text: widget.existingAddress?.pincode ?? '');
    if (widget.existingAddress == null) {
      DeliveryPincode.get().then((p) {
        if (p != null && mounted && _pincodeController.text.isEmpty) {
          _pincodeController.text = p;
        }
      });
    }
  }

  Future<void> _loadLocations() async {
    try {
      final data = jsonDecode(
              await rootBundle.loadString('assets/loadLocation_data.json'))
          as Map<String, dynamic>;
      List<String> strings(Object? v) =>
          v is List ? v.map((e) => e.toString()).toList() : <String>[];
      Map<String, List<String>> lists(Object? v) => v is Map
          ? v.map((k, val) => MapEntry(k.toString(), strings(val)))
          : <String, List<String>>{};
      if (!mounted) return;
      setState(() {
        _states = strings(data['states']);
        _districts = lists(data['districts']);
        _talukas = lists(data['talukas']);
      });
    } catch (e) {
      debugPrint('Location list failed to load: $e');
    }
  }

  /// [options] plus [current] when it isn't in the list (an older address
  /// typed by hand), so editing never silently drops what was saved.
  List<String> _withCurrent(List<String> options, String? current) {
    final list = [...options]..sort();
    if (current != null && !list.contains(current)) list.insert(0, current);
    return list;
  }

  Future<void> _saveAddress() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);

    final address = Address(
      id: widget.existingAddress?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      fullName: _nameController.text.trim(),
      phone: _phoneController.text.trim(),
      houseDetails: _houseController.text.trim(),
      village: _villageController.text.trim(),
      taluka: _taluka ?? '',
      district: _district ?? '',
      state: _state ?? '',
      pincode: _pincodeController.text.trim(),
    );

    // Editing updates the same address (keeping whether it's the default);
    // only "Add new" creates one. Previously both paths added a new one.
    final existing = widget.existingAddress;
    if (existing != null) {
      await AddressService.updateAddress(
          address.copyWith(isDefault: existing.isDefault));
    } else {
      final added = await AddressService.addAddress(address);
      if (!added) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Address_limit_reached'.tr(namedArgs: {
          'count': '${AddressService.maxAddresses}'
        }))));
        return;
      }
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existingAddress == null ? 'Add_New_Address'.tr() : 'Edit_Address'.tr()),
        backgroundColor: kFertilizerBrandColor,
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _buildField(_nameController, 'full_name'.tr(), Icons.person),
              const SizedBox(height: 12),
              _buildField(_phoneController, 'phone'.tr(), Icons.phone, keyboardType: TextInputType.phone),
              const SizedBox(height: 12),
              _buildField(_houseController, 'House No.,_Street,_Landmark'.tr(), Icons.home),
              const SizedBox(height: 12),
              _buildField(_villageController, 'village'.tr(), Icons.location_city),
              const SizedBox(height: 12),
              _buildDropdown(
                label: 'state'.tr(),
                icon: Icons.public,
                value: _state,
                options: _withCurrent(_states, _state),
                onChanged: (v) => setState(() {
                  if (v == _state) return;
                  _state = v;
                  _district = null;
                  _taluka = null;
                }),
              ),
              const SizedBox(height: 12),
              _buildDropdown(
                label: 'district'.tr(),
                icon: Icons.location_on,
                value: _district,
                options: _withCurrent(_districts[_state] ?? const [], _district),
                onChanged: (v) => setState(() {
                  if (v == _district) return;
                  _district = v;
                  _taluka = null;
                }),
              ),
              const SizedBox(height: 12),
              _buildDropdown(
                label: 'Taluka/Tehsil'.tr(),
                icon: Icons.maps_ugc,
                value: _taluka,
                options: _withCurrent(_talukas[_district] ?? const [], _taluka),
                onChanged: (v) => setState(() => _taluka = v),
              ),
              const SizedBox(height: 12),
              _buildField(_pincodeController, 'pincode'.tr(), Icons.pin_drop,
                  keyboardType: TextInputType.number),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: _saving ? null : _saveAddress,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kFertilizerBrandColor,
                  minimumSize: const Size(double.infinity, 56),
                ),
                child: const Text('Save_Address', style: TextStyle(fontSize: 18, color: Colors.white)).tr(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDropdown({
    required String label,
    required IconData icon,
    required String? value,
    required List<String> options,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      // Rebuild when the parent choice changes so the value resets cleanly.
      key: ValueKey('$label|$value|${options.length}'),
      initialValue: options.contains(value) ? value : null,
      isExpanded: true,
      items: options
          .map((o) => DropdownMenuItem(
              value: o, child: Text(o, overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged: options.isEmpty ? null : onChanged,
      validator: (v) => (v ?? '').isEmpty ? 'Required'.tr() : null,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: kFertilizerBrandColor),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildField(TextEditingController c, String label, IconData icon, {TextInputType? keyboardType}) {
    return TextFormField(
      controller: c,
      keyboardType: keyboardType,
      validator: (v) {
        final t = (v ?? '').trim();
        if (t.isEmpty) return 'Required'.tr();
        if (identical(c, _phoneController) &&
            !RegExp(r'^(\+?91)?\d{10}$').hasMatch(t.replaceAll(' ', ''))) {
          return 'Enter_valid_phone'.tr();
        }
        if (identical(c, _pincodeController) &&
            !RegExp(r'^[1-9]\d{5}$').hasMatch(t)) {
          return 'Enter_valid_pincode'.tr();
        }
        return null;
      },
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: kFertilizerBrandColor),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}