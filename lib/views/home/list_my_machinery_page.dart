import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:http/http.dart' as http;
import '../services/api_config.dart';
import '../services/image_compression.dart';
import '../services/user_session.dart';
import '../../src/shared/presentation/widgets/app_message_dialog.dart';

class ListMyMachineryPage extends StatefulWidget {
  const ListMyMachineryPage({Key? key}) : super(key: key);

  @override
  State<ListMyMachineryPage> createState() => _ListMyMachineryPageState();
}

class _ListMyMachineryPageState extends State<ListMyMachineryPage> {
  Map<String, dynamic>? selectedMachine;
  List<Map<String, dynamic>> selectedWorkTypes = [];
  List<Map<String, dynamic>> machineryData = [];
  List<Map<String, dynamic>> workTypePool = [];

  final TextEditingController vehicleCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  File? image;

  bool isLoading = true;
  bool isSubmitting = false;

  bool machineError = false;
  bool workTypeError = false;
  bool vehicleError = false;
  bool imageError = false;

  bool isValidVehicleNumber(String value) {
  final regExp = RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z]{2}[0-9]{4}$');
  return regExp.hasMatch(value);
}

  // ---------------------------------------------------------------------
  // External machine owners list machines through
  // `machine_inventory/create_machine_inventory_item` (machine, work types,
  // pincodes, rate, availability, operator) instead of the vehicle-number +
  // photo `add_my_machine` flow everyone else uses.
  // ---------------------------------------------------------------------
  bool get _isOwner => UserSession.isExternalMachineOwner;

  static const _kRateTypes = ['Per Hour', 'Per Acre', 'Per Day'];
  static const _kAvailability = ['Available', 'Unavailable'];

  /// `{id, name}` pairs; the owner themself is always first as "Myself".
  List<Map<String, String>> operators = [];
  String? selectedOperatorId;
  final List<String> pincodes = [];
  final TextEditingController pincodeCtrl = TextEditingController();
  final TextEditingController rateCtrl = TextEditingController();
  String rateType = _kRateTypes.first;
  String availability = _kAvailability.first;
  bool pincodeError = false;
  bool rateError = false;
  bool operatorError = false;

  @override
  void initState() {
    super.initState();
    if (_isOwner) {
      // Pre-fill the owner's own pincode when the login response has one.
      final ownPincode = UserSession.user?['pincode']?.toString().trim() ?? '';
      if (RegExp(r'^\d{6}$').hasMatch(ownPincode)) pincodes.add(ownPincode);
    }
    _loadInitialData();
  }

  /// Master data and (for owners) the operator list load together, and the
  /// form shows once both are back.
  Future<void> _loadInitialData() async {
    await Future.wait([
      _fetchMachineryData(),
      if (_isOwner) _fetchOperators(),
    ]);
    if (mounted) setState(() => isLoading = false);
  }

  Future<void> _fetchOperators() async {
    final ownerId = UserSession.userId ?? '';
    final list = <Map<String, String>>[
      {'id': ownerId, 'name': 'Myself'.tr()},
    ];
    try {
      final res = await http.post(
        Uri.parse("${KD.api}/machine_owner/get_machine_owner_operators"),
        headers: KD.headers,
        body: jsonEncode({"userId": ownerId}),
      );
      final data = jsonDecode(res.body);
      if (res.statusCode == 200 && data["status"] == "success") {
        for (final op in (data["results"] as List? ?? const [])) {
          if (op is! Map) continue;
          final id = (op["_id"] ?? '').toString();
          if (id.isEmpty || id == ownerId) continue;
          final name = [op["first_name"], op["last_name"]]
              .map((v) => (v ?? '').toString().trim())
              .where((v) => v.isNotEmpty)
              .join(' ');
          list.add({'id': id, 'name': name.isEmpty ? id : name});
        }
      }
    } catch (_) {
      // Operators failing to load still leaves "Myself" selectable.
    }
    operators = list;
    selectedOperatorId = ownerId;
  }

  void _addPincode() {
    final value = pincodeCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(value)) {
      setState(() => pincodeError = true);
      return;
    }
    setState(() {
      if (!pincodes.contains(value)) pincodes.add(value);
      pincodeCtrl.clear();
      pincodeError = false;
    });
  }

  Future<void> _submitInventoryItem() async {
    // A typed but not-yet-added pincode counts too, so it isn't lost.
    final pending = pincodeCtrl.text.trim();
    if (RegExp(r'^\d{6}$').hasMatch(pending) && !pincodes.contains(pending)) {
      pincodes.add(pending);
      pincodeCtrl.clear();
    }
    final rate = num.tryParse(rateCtrl.text.trim());

    setState(() {
      machineError = selectedMachine == null;
      workTypeError = selectedWorkTypes.isEmpty;
      pincodeError = pincodes.isEmpty;
      rateError = rate == null || rate <= 0;
      operatorError = (selectedOperatorId ?? '').isEmpty;
    });
    if (machineError ||
        workTypeError ||
        pincodeError ||
        rateError ||
        operatorError) {
      return;
    }

    setState(() => isSubmitting = true);
    try {
      final payload = {
        "userId": UserSession.userId ?? "",
        "machineName": (selectedMachine!["name_in_english"] ??
                selectedMachine!["name"] ??
                "")
            .toString(),
        "machineType": selectedWorkTypes
            .map((w) => (w["type_in_english"] ?? w["type"] ?? "").toString())
            .where((t) => t.isNotEmpty)
            .toList(),
        "pincodes": pincodes,
        "rateAmount": rate,
        "rateType": rateType,
        "availabilityStatus": availability,
        "operatorId": selectedOperatorId,
      };

      final res = await http.post(
        Uri.parse("${KD.api}/machine_inventory/create_machine_inventory_item"),
        headers: KD.headers,
        body: jsonEncode(payload),
      );

      Map<String, dynamic>? data;
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {
        // Non-JSON body: handled as a failure below.
      }
      if (!mounted) return;

      if ((res.statusCode == 200 || res.statusCode == 201) &&
          data?["status"] == "success") {
        await showAppMessageDialog(
          context,
          title: "Success".tr(),
          message: "Machinery_added_successfully".tr(),
        );
        if (!mounted) return;
        Navigator.pop(context);
      } else {
        await showAppMessageDialog(
          context,
          message: data?["message"]?.toString() ??
              "Failed to add machinery. Please try again.".tr(),
          isError: true,
        );
      }
    } catch (_) {
      if (!mounted) return;
      await showAppMessageDialog(
        context,
        message: "Please_check_your_internet_connection".tr(),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  Future<void> _fetchMachineryData() async {
    try {
      final res = await http.post(
        Uri.parse("${KD.api}/app/get_master_data"),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({"type": "machine"}),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data["status"] == "success") {
          machineryData = List<Map<String, dynamic>>.from(
            data["results"][0]["machinery_type"],
          );
        }
      }
    } catch (e) {
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 70, // keep as fallback
      maxWidth: 1200,
      maxHeight: 1200,
    );

    if (picked == null) return;

    try {
      // ← This is the important part
      final originalFile = File(picked.path);
      final compressedFile =
          await optimizeImage(originalFile); // ← reuse your existing function!

      if (!mounted) return;
      setState(() {
        image = compressedFile;
        imageError = false;
      });
    } catch (e) {
      // fallback to original if compression fails (or show error)
      if (mounted) {
        setState(() {
          image = File(picked.path);
          imageError = false;
        });
      }
    }
  }

  void _showImagePicker() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: Text("Camera".tr()),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text("Gallery".tr()),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _networkImage(String? url, {double h = 90, double w = 130}) {
    if (url == null || url.isEmpty) {
      return Container(height: h, width: w, color: Colors.grey.shade200);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url,
        height: h,
        width: w,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(color: Colors.grey.shade200),
      ),
    );
  }

  void _openWorkTypeSelector(bool isKannada) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (context, setSheet) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.85,
              child: Column(
                children: [
                  Text("Select_Work_Type".tr(),
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.builder(
                      itemCount: workTypePool.length,
                      itemBuilder: (_, i) {
                        final w = workTypePool[i];
                        final name = isKannada
                            ? (w["type_in_kannada"] ?? w["type_in_english"])
                            : (w["type_in_english"] ?? w["type"]);

                        final selected = selectedWorkTypes.contains(w);

                        return GestureDetector(
                          onTap: () {
                            setSheet(() {
                              selected
                                  ? selectedWorkTypes.remove(w)
                                  : selectedWorkTypes.add(w);
                            });
                            setState(() => workTypeError = false);
                          },
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected
                                    ? const Color.fromARGB(255, 29, 108, 92)
                                    : Colors.grey.shade300,
                                width: selected ? 3 : 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                _networkImage(w["image"]),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    name,
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color.fromARGB(255, 29, 108, 92),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30)),
                      ),
                      child: Text("Done".tr(),
                          style: const TextStyle(fontSize: 18)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showGenericError() {
    if (!mounted) return;
    showAppMessageDialog(
      context,
      message: "Failed to add machinery. Please try again.".tr(),
      isError: true,
    );
  }

  Future<void> _submit() async {
    if (_isOwner) return _submitInventoryItem();
    setState(() {
      machineError = selectedMachine == null;
      workTypeError = selectedWorkTypes.isEmpty;
      final vehicle = vehicleCtrl.text.trim().toUpperCase();

      vehicleError = vehicle.isEmpty || !isValidVehicleNumber(vehicle);
      imageError = image == null;
    });

    if (machineError || workTypeError || vehicleError || imageError) return;

    if (!mounted) return;
    setState(() => isSubmitting = true);

    try {
      // 1. Get original filename
      final String fileName = image!.path.split(Platform.pathSeparator).last;

      // 2. Upload image first
      final uploadUri = Uri.parse("${KD.api}/upload_document");
      final uploadRequest = http.MultipartRequest('POST', uploadUri);

      uploadRequest.files
          .add(await http.MultipartFile.fromPath('file', image!.path));

      final uploadResponse = await uploadRequest.send();
      final uploadBody = await uploadResponse.stream.bytesToString();

      if (uploadResponse.statusCode >= 400) {
        throw Exception(
            "Image upload failed: ${uploadResponse.statusCode} - $uploadBody");
      }

      // 3. Send metadata as JSON
      final addUri = Uri.parse("${KD.api}/app/add_my_machine");

      final payload = {
        "userId": UserSession.userId ?? "",
        "machine": [
          selectedMachine!["name_in_english"] ?? selectedMachine!["name"] ?? ""
        ],
        "workTypes": selectedWorkTypes
            .map((w) => w["type_in_english"] ?? w["type"] ?? "")
            .where((t) => t.isNotEmpty)
            .toList(),
        "vehicleNumber": vehicleCtrl.text.trim().toUpperCase(),
        "fileName": "",
      };

      final addResponse = await http.post(
        addUri,
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(payload),
      );

      if (addResponse.statusCode == 200 || addResponse.statusCode == 201) {
        try {
          final responseData = jsonDecode(addResponse.body);

          if (responseData["status"] == "success") {
            // ── Real success ──
            if (!mounted) return;
            await showAppMessageDialog(
              context,
              title: "Success".tr(),
              message: "Machinery_added_successfully".tr(),
            );
            if (!mounted) return;
            Navigator.pop(context);
          } else {
            // ── HTTP 200 but logical failure ──
            final message = responseData["message"] ?? "Operation failed";
            if (!mounted) return;
            await showAppMessageDialog(
              context,
              message: message.tr(args: [message]),
              isError: true,
            );
          }
        } catch (parseError) {
          // JSON parsing failed → very unexpected response
          _showGenericError();
        }
      } else {
        // ── Real server error (400, 500, timeout, etc.) ──
        _showGenericError();
      }
    } catch (e) {
      if (!mounted) return;
      await showAppMessageDialog(
        context,
        message: "Failed to add machinery. Please try again.".tr(),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKannada = Localizations.localeOf(context).languageCode == 'kn';

    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        title: Text("List_My_Machines".tr(),
            style: TextStyle(color: Colors.white)),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ... (rest of your UI remains the same)
                        DropdownMenu<Map<String, dynamic>>(
                          width: MediaQuery.of(context).size.width - 64,
                          hintText: "Select_Machinery".tr(),
                          inputDecorationTheme: _outlineTheme(machineError),
                          dropdownMenuEntries: machineryData.map((m) {
                            final name = isKannada
                                ? (m["name_in_kannada"] ?? m["name_in_english"])
                                : (m["name_in_english"] ?? m["name"]);
                            return DropdownMenuEntry(
                              value: m,
                              label: name,
                              labelWidget: Row(
                                children: [
                                  _networkImage(m["image"]),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Text(
                                      name,
                                      style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onSelected: (v) {
                            setState(() {
                              selectedMachine = v;
                              machineError = false;
                              workTypePool = List<Map<String, dynamic>>.from(
                                  v?["work_types"] ?? []);
                              selectedWorkTypes.clear();
                            });
                          },
                        ),

                        if (machineError)
                          _error("Please_select_the_machinery_first"),

                        const SizedBox(height: 24),

                        GestureDetector(
                          onTap: () {
                            if (selectedMachine == null) {
                              setState(() => machineError = true);
                              return;
                            }
                            _openWorkTypeSelector(isKannada);
                          },
                          child: _box(
                            error: workTypeError,
                            child: selectedWorkTypes.isEmpty
                                ? Text("Select_Work_Type".tr(),
                                    style:
                                        TextStyle(color: Colors.grey.shade500))
                                : Wrap(
                                    spacing: 8,
                                    children: selectedWorkTypes.map((w) {
                                      final name = isKannada
                                          ? (w["type_in_kannada"] ??
                                              w["type_in_english"])
                                          : (w["type_in_english"] ?? w["type"]);
                                      return Chip(label: Text(name));
                                    }).toList(),
                                  ),
                          ),
                        ),

                        if (workTypeError)
                          _error("Please_select_at_least_one_work_type"),

                        const SizedBox(height: 24),

                        if (_isOwner) ..._buildOwnerFields() else ...[
                        TextFormField(
                          controller: vehicleCtrl,
                          maxLength: 10,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                                RegExp("[A-Za-z0-9]")),
                          ],
                          onChanged: (v) {
                            final upper = v.toUpperCase();
                            if (v != upper) {
                              vehicleCtrl.value = vehicleCtrl.value.copyWith(
                                text: upper,
                                selection: TextSelection.collapsed(
                                    offset: upper.length),
                              );
                            }
                            setState(() => vehicleError = false);
                          },
                          decoration: _vehicleDecoration(vehicleError),
                        ),

                        if (vehicleError)
                          _error(
                              "Enter valid vehicle number (e.g., AP09AB1234)"),

                        const SizedBox(height: 24),

                        GestureDetector(
                          onTap: isSubmitting ? null : _showImagePicker,
                          child: Container(
                            height: 120,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: image == null
                                ? Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.camera_alt),
                                      const SizedBox(height: 6),
                                      Text("Please_upload_the_image".tr()),
                                    ],
                                  )
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.file(image!,
                                        fit: BoxFit.cover,
                                        width: double.infinity),
                                  ),
                          ),
                        ),

                        if (imageError) _error("Please_upload_the_image"),
                        ],

                        const SizedBox(height: 32),

                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            onPressed: isSubmitting ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor:
                                  const Color.fromARGB(255, 29, 108, 92),
                            ),
                            child: isSubmitting
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                        color: Colors.white, strokeWidth: 2),
                                  )
                                : Text("Submit".tr()),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (isSubmitting)
                  Container(
                    color: Colors.black26,
                    child: const Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
    );
  }

  /// Pincodes, rate, availability and operator — the machine-owner fields
  /// that replace vehicle number + photo.
  List<Widget> _buildOwnerFields() {
    const brand = Color.fromARGB(255, 29, 108, 92);
    return [
      // Pincodes served: type one, tap +, repeat. Shown as removable chips.
      TextField(
        controller: pincodeCtrl,
        keyboardType: TextInputType.number,
        maxLength: 6,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) {
          if (pincodeError) setState(() => pincodeError = false);
        },
        onSubmitted: (_) => _addPincode(),
        decoration: _ownerDecoration("MO_Pincodes", pincodeError).copyWith(
          hintText: "MO_Enter_pincode".tr(),
          counterText: "",
          suffixIcon: IconButton(
            icon: const Icon(Icons.add_circle, color: brand),
            onPressed: _addPincode,
          ),
        ),
      ),
      if (pincodes.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: pincodes
              .map((p) => Chip(
                    label: Text(p),
                    onDeleted: () => setState(() => pincodes.remove(p)),
                  ))
              .toList(),
        ),
      ],
      if (pincodeError) _error("MO_Add_valid_pincode"),

      const SizedBox(height: 24),

      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: rateCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              onChanged: (_) {
                if (rateError) setState(() => rateError = false);
              },
              decoration: _ownerDecoration("MO_Rate_Amount", rateError)
                  .copyWith(prefixText: "₹ "),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<String>(
              value: rateType,
              isExpanded: true,
              decoration: _ownerDecoration("MO_Rate_Type", false),
              items: _kRateTypes
                  .map((t) => DropdownMenuItem(
                        value: t,
                        child: Text(_rateTypeLabel(t)),
                      ))
                  .toList(),
              onChanged: (v) => setState(() => rateType = v ?? rateType),
            ),
          ),
        ],
      ),
      if (rateError) _error("MO_Enter_valid_rate"),

      const SizedBox(height: 24),

      Text("MO_Availability".tr(),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: _kAvailability
            .map((a) => ChoiceChip(
                  label: Text(a == 'Available'
                      ? "MO_Available".tr()
                      : "MO_Unavailable".tr()),
                  selected: availability == a,
                  selectedColor: brand.withOpacity(0.15),
                  onSelected: (_) => setState(() => availability = a),
                ))
            .toList(),
      ),

      const SizedBox(height: 24),

      DropdownButtonFormField<String>(
        value: selectedOperatorId,
        isExpanded: true,
        decoration: _ownerDecoration("MO_Operator", operatorError),
        items: operators
            .map((o) => DropdownMenuItem(
                  value: o['id'],
                  child: Text(o['name'] ?? ''),
                ))
            .toList(),
        onChanged: (v) => setState(() {
          selectedOperatorId = v;
          operatorError = false;
        }),
      ),
      if (operatorError) _error("MO_Select_operator"),
    ];
  }

  String _rateTypeLabel(String type) {
    switch (type) {
      case 'Per Acre':
        return "MO_Per_Acre".tr();
      case 'Per Day':
        return "MO_Per_Day".tr();
      default:
        return "MO_Per_Hour".tr();
    }
  }

  InputDecoration _ownerDecoration(String labelKey, bool error) =>
      InputDecoration(
        labelText: labelKey.tr(),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: error ? Colors.red : Colors.grey, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: error ? Colors.red : const Color.fromARGB(255, 29, 108, 92),
            width: 2.5,
          ),
        ),
      );

  Widget _error(String key) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(key.tr(),
            style: const TextStyle(color: Colors.red, fontSize: 12)),
      );

  Widget _box({required Widget child, bool error = false}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: error ? Colors.red : Colors.grey, width: 2),
        ),
        child: child,
      );

  InputDecoration _vehicleDecoration(bool error) => InputDecoration(
        labelText: "Vehicle_Number".tr(),
        counterText: "",
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: error ? Colors.red : Colors.grey, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: error ? Colors.red : const Color.fromARGB(255, 29, 108, 92),
            width: 2.5,
          ),
        ),
      );

  InputDecorationTheme _outlineTheme(bool error) => InputDecorationTheme(
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: error ? Colors.red : Colors.grey, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: error ? Colors.red : const Color.fromARGB(255, 29, 108, 92),
            width: 2.5,
          ),
        ),
      );

  @override
  void dispose() {
    vehicleCtrl.dispose();
    pincodeCtrl.dispose();
    rateCtrl.dispose();
    super.dispose();
  }
}
