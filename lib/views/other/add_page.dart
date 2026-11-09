import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:mainproject1/views/marketplace/Market_page.dart';
import 'package:mainproject1/views/services/api_config.dart';
import 'package:mainproject1/views/services/image_compression.dart';
import '../../src/shared/presentation/widgets/app_message_dialog.dart';
import '../services/user_session.dart';

class AddMarketPostPage extends StatefulWidget {
  final Map<String, dynamic> userData;
  final String phoneNumber;
  final bool isUserExists;

  const AddMarketPostPage({
    Key? key,
    required this.userData,
    required this.phoneNumber,
    required this.isUserExists,
  }) : super(key: key);

  @override
  _AddMarketPostPageState createState() => _AddMarketPostPageState();
}

class _AddMarketPostPageState extends State<AddMarketPostPage> {
  int _currentStep = 0;
  String? _selectedCategory;
  String? _cropName;
  String? _description;
  String? _phoneNumber;
  String? _price;
  String? _base64Image;
  String? _fileName;
  String? _selectedState;
  String? _selectedDistrict;
  String? _selectedTaluka;
  String? _selectedVillage;
  String? _pincode;
  bool _isSubmitting = false;
  bool _hasSubmitted = false;

  final _formKeyStep1 = GlobalKey<FormState>();

  final Map<String, Map<String, String>> _categoryFieldLabels = {
    'cattle': {
      'cropName': 'Cattle_Name'.tr(),
      'description': 'Cattle_Description'.tr(),
      'price': 'Price'.tr(),
    },
    'crop': {
      'cropName': 'crop_Name'.tr(),
      'description': 'Crop_Description'.tr(),
      'price': 'Price'.tr(),
    },
    'land': {
      'cropName': 'Land_Name'.tr(),
      'description': 'Land_Description'.tr(),
      'price': 'Price'.tr(),
    },
    'machinery': {
      'cropName': 'Machine_Name'.tr(),
      'description': 'Machine_Description'.tr(),
      'price': 'Price'.tr(),
    },
  };

  final Map<String, List<Map<String, String>>> _categoryOptions = {
    'cattle': [
      {'key': 'Cow', 'image': 'assets/cow.png'},
      {'name': 'Ox', 'image': 'assets/oxnew.png'},
      {'name': 'Buffalo', 'image': 'assets/Buffalom.png'},
      {'name': 'Sheep', 'image': 'assets/Sheep.png'},
      {'name': 'Goat', 'image': 'assets/goat (2).png'},
      {'name': 'Hen', 'image': 'assets/Henm.png'},
      {'name': 'Duck', 'image': 'assets/Duck.png'},
    ],
    'crop': [
      {'name': 'Pulses', 'image': 'assets/pulses.png'},
      {'name': 'Oil Seed', 'image': 'assets/oil_seedsm.png'},
      {'name': 'Fruits', 'image': 'assets/fruitsm.png'},
      {'name': 'Vegetables', 'image': 'assets/vegetablesm.png'},
      {'name': 'Cereals', 'image': 'assets/cerealsm.png'},
      {'name': 'Dry Fruits', 'image': 'assets/dryfruitsm.png'}
    ],
    'land': [
      {'name': 'Home', 'image': 'assets/homen.webp'},
      {'name': 'Plots', 'image': 'assets/Plots.png'},
      {'name': 'Dry Land', 'image': 'assets/DryLand.png'},
      {'name': 'Irrigation Land', 'image': 'assets/irrigationland.png'}
    ],
    'machinery': [
      {'name': 'Transport Vehicles', 'image': 'assets/Transportm.png'},
      {'name': 'Farming Machines', 'image': 'assets/FarmingMachine.png'},
      {'name': 'Farming Equipment', 'image': 'assets/FarmingEqui.png'},
    ],
  };

  Map<String, String> _currentFieldLabels = {
    'cropName': 'Title',
    'description': 'description',
    'price': 'price',
  };

  @override
  void initState() {
    super.initState();
    final user = UserSession.user ?? {};
    _phoneNumber = user['phone'] ?? widget.phoneNumber;
    _pincode = (user['pincode'] ?? '').toString();
    _selectedState = user['state'];
    _selectedDistrict = user['district'];
    _selectedTaluka = user['taluka'];
    _selectedVillage = user['village'];
  }

  void _handleBack() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    }
  }

  void _updateFieldLabels(String? cat) {
    if (cat != null && _categoryFieldLabels.containsKey(cat)) {
      setState(() {
        _currentFieldLabels = _categoryFieldLabels[cat]!;
      });
    }
  }

  void _validateCurrentStep() {
    if (_currentStep == 1) {
      _formKeyStep1.currentState?.validate();
    }
  }

  bool isFormValid() {
    return _selectedCategory != null &&
        _cropName != null &&
        _cropName!.isNotEmpty &&
        _description != null &&
        _description!.isNotEmpty &&
        _phoneNumber != null &&
        _phoneNumber!.length == 10 &&
        _price != null &&
        _price!.isNotEmpty &&
        _base64Image != null &&
        _base64Image!.isNotEmpty &&
        _selectedState != null &&
        _selectedDistrict != null &&
        _selectedTaluka != null &&
        _selectedVillage != null &&
        _pincode != null &&
        _pincode!.length == 6;
  }

  Widget _buildStep0() {
    final Map<String, String> categoryImages = {
      'cattle': 'assets/cattlen.png',
      'crop': 'assets/cropn.png',
      'land': 'assets/propn.jpg',
      'machinery': 'assets/Machinen.png',
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final double screenWidth = constraints.maxWidth;
        const double spacing = 16;

        final double squareSize = (screenWidth - (spacing * 3)) / 2;

        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            mainAxisExtent: squareSize + 60, // increased text space
          ),
          itemCount: 4,
          itemBuilder: (context, index) {
            final key = _categoryFieldLabels.keys.elementAt(index);
            final isSelected = _selectedCategory == key;

            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedCategory = key;
                  _updateFieldLabels(key);
                  _currentStep = 1;
                });
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: squareSize,
                    width: squareSize,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: isSelected ? Colors.green : Colors.transparent,
                        width: 3,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black12,
                          blurRadius: 10,
                          offset: Offset(0, 6),
                        ),
                      ],
                      image: DecorationImage(
                        image: AssetImage(categoryImages[key]!),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 40, // controlled height
                    child: Center(
                      child: Text(
                        tr(key[0].toUpperCase() + key.substring(1)),
                        textAlign: TextAlign.center,
                        maxLines: 2, // 👈 prevents overflow
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.green.shade800
                              : Colors.black87,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStep1() {
    final currentOptions = _categoryOptions[_selectedCategory] ?? [];

    return SingleChildScrollView(
      child: Form(
        key: _formKeyStep1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownSearch<String>(
              items: currentOptions
                  .where((e) => e['name'] != null)
                  .map((e) => e['name']!)
                  .toList(),
              dropdownDecoratorProps: DropDownDecoratorProps(
                dropdownSearchDecoration: InputDecoration(
                  labelText:
                      tr(_currentFieldLabels['cropName'] ?? "Title".tr()),
                  labelStyle: TextStyle(color: Colors.grey[600]),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8)),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade400),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Color(0xFF00AD83), width: 2),
                  ),
                  errorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.red, width: 2),
                  ),
                  focusedErrorBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.red, width: 2),
                  ),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                ),
              ),
              onChanged: (val) {
                setState(() {
                  _cropName = val;
                  if (_hasSubmitted) _validateCurrentStep();
                });
              },
              selectedItem: _cropName,
              validator: (value) =>
                  value == null ? tr('Please_select_a_title') : null,
              popupProps: PopupProps.menu(
                showSearchBox: false,
                constraints: const BoxConstraints(maxHeight: 400),
                itemBuilder: (context, item, isSelected) {
                  final option = currentOptions.firstWhere(
                    (e) => e['name'] == item,
                    orElse: () => {'name': item, 'image': 'assets/default.png'},
                  );
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    color: isSelected ? Colors.green[50] : null,
                    child: Row(
                      children: [
                        Image.asset(
                          option['image'] ?? 'assets/default.png',
                          width: 90,
                          height: 90,
                          fit: BoxFit.cover,
                          errorBuilder: (c, e, s) =>
                              Icon(Icons.image_not_supported, size: 30),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            SizedBox(height: 16),
            TextFormField(
              decoration: InputDecoration(
                labelText: tr(
                    _currentFieldLabels['description'] ?? "description".tr()),
                labelStyle: TextStyle(color: Colors.grey[600]),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey.shade400),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Color(0xFF00AD83), width: 2),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.red, width: 2),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.red, width: 2),
                ),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onChanged: (val) {
                _description = val;
                if (_hasSubmitted) _validateCurrentStep();
                setState(() {});
              },
              initialValue: _description,
              validator: (value) => value == null || value.trim().isEmpty
                  ? tr('Please_enter_a_description')
                  : null,
            ),
            SizedBox(height: 16),
            TextFormField(
              decoration: InputDecoration(
                labelText: tr("phone_number_label"),
                labelStyle: TextStyle(color: Colors.grey[600]),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey.shade400),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Color(0xFF00AD83), width: 2),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.red, width: 2),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.red, width: 2),
                ),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              onChanged: (val) {
                _phoneNumber = val;
                if (_hasSubmitted) _validateCurrentStep();
                setState(() {});
              },
              initialValue: _phoneNumber,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return tr('please_enter_phone_number');
                }
                if (value.length != 10) {
                  return tr('phone_number_must_be_10_digits');
                }
                return null;
              },
            ),
            SizedBox(height: 16),
            TextFormField(
              decoration: InputDecoration(
                labelText: tr(_currentFieldLabels['price'] ?? "price".tr()),
                labelStyle: TextStyle(color: Colors.grey[600]),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey.shade400),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Color(0xFF00AD83), width: 2),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.red, width: 2),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.red, width: 2),
                ),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              keyboardType: TextInputType.number,
              onChanged: (val) {
                _price = val;
                if (_hasSubmitted) _validateCurrentStep();
                setState(() {});
              },
              initialValue: _price,
              validator: (value) => value == null || value.trim().isEmpty
                  ? tr('Please_enter_a_price')
                  : null,
            ),
            SizedBox(height: 16),
            GestureDetector(
              onTap: _base64Image == null ? _pickImage : null,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 15),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: _hasSubmitted && _base64Image == null
                        ? Colors.red
                        : Colors.grey.shade400,
                    width: _hasSubmitted && _base64Image == null ? 2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.camera_alt,
                        color: _hasSubmitted && _base64Image == null
                            ? Colors.red
                            : Colors.grey.shade400),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _base64Image == null
                            ? tr("Upload_Image")
                            : tr("Image selected: ${_fileName ?? 'Base64'}"),
                        style: TextStyle(
                          color: _hasSubmitted && _base64Image == null
                              ? Colors.red
                              : Colors.grey.shade400,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_base64Image != null)
                      IconButton(
                        icon: Icon(Icons.clear, color: Colors.grey.shade400),
                        onPressed: () {
                          setState(() {
                            _base64Image = null;
                            _fileName = null;
                            if (_hasSubmitted) _validateCurrentStep();
                          });
                        },
                      ),
                  ],
                ),
              ),
            ),
            if (_hasSubmitted && _base64Image == null)
              Padding(
                padding: EdgeInsets.only(top: 8, left: 12),
                child: Text(
                  tr('Please_upload_an_image'),
                  style: TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
            SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _GradientButton(
                  text: tr("Back"),
                  onPressed: _handleBack,
                  gradientColors: [Colors.grey, Colors.grey],
                ),
                _GradientButton(
                  text: tr("submit"),
                  onPressed: _isSubmitting ? null : _submitMarketPost,
                  gradientColors: isFormValid()
                      ? [
                          Color.fromARGB(255, 29, 108, 92),
                          Color.fromARGB(255, 29, 108, 92)
                        ]
                      : [Colors.grey[400]!, Colors.grey[400]!],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitMarketPost() async {
    setState(() => _hasSubmitted = true);

    if (!_formKeyStep1.currentState!.validate() || !isFormValid()) {
      setState(() => _isSubmitting = false);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      bool imageUploaded = false;
      for (int attempt = 1; attempt <= 3; attempt++) {
        var imageRequest = http.MultipartRequest(
          'POST',
          Uri.parse('${KD.api}/upload_document'),
        );
        imageRequest.files.add(
          http.MultipartFile.fromBytes(
            'file',
            base64Decode(_base64Image!),
            filename: _fileName,
          ),
        );
        var imageResponse = await imageRequest.send();
        await imageResponse.stream.bytesToString(); // read response (optional)

        if (imageResponse.statusCode == 200 ||
          imageResponse.statusCode == 201) {
         imageUploaded = true;
          break;
        }   



        if (attempt < 3) {
          await Future.delayed(Duration(milliseconds: 500));
        } else {
          await showAppMessageDialog(context,
              message:
                  "${tr('Failed_to_upload_image')}: Status ${imageResponse.statusCode}",
              isError: true);
          setState(() => _isSubmitting = false);
          return;
        }
      }

      if (!imageUploaded) return;

      Map<String, dynamic> postData = {
        "farmer_id": UserSession.userId,
        "phoneNumber": _phoneNumber ?? '',
        "cropName": _cropName ?? '',
        "description": _description ?? '',
        "price": int.tryParse(_price ?? '0') ?? 0,
        // Quantity is no longer collected from the farmer — the backend
        // still requires the field, so send a placeholder value.
        "quantity": 1,
        "state": _selectedState ?? '',
        "district": _selectedDistrict ?? '',
        "taluka": _selectedTaluka ?? '',
        "village": _selectedVillage ?? '',
        "pincode": _pincode ?? '',
        "category": _selectedCategory,
        "fileName": _fileName,
      };

      bool postCreated = false;
      for (int attempt = 1; attempt <= 3; attempt++) {
        final postResponse = await http.post(
          Uri.parse('${KD.api}/admin/insert_market_post'),
          headers: <String, String>{
            'Content-Type': 'application/json; charset=UTF-8',
          },
          body: jsonEncode(postData),
        );

        if (postResponse.statusCode == 200 || postResponse.statusCode == 201) {
          postCreated = true;
          // Wait for the confirmation dialog to close before tearing down
          // this screen's navigation stack — matches the Order Placed
          // pattern used after checkout.
          await showAppMessageDialog(
            context,
            title: tr("Submission_Successful"),
            message: tr("Market_Post_Initiated_Successfully."),
          );
          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => MarketPage()),
          );
          break;
        }

        if (attempt < 3) {
          await Future.delayed(Duration(milliseconds: 500));
        } else {
          final responseData = jsonDecode(postResponse.body);
          await showAppMessageDialog(context,
              message:
                  "${tr('Failed_to_add_post')}: ${responseData['message'] ?? 'Status ${postResponse.statusCode}'}",
              isError: true);
        }
      }

      if (!postCreated) {
        setState(() => _isSubmitting = false);
      }
    } on SocketException {
      showAppMessageDialog(context,
          message: tr("Please_check_your_internet_connection"),
          isError: true);
    } catch (e) {
      print("Submission error: $e");
      showAppMessageDialog(context,
          message: "${tr('An_unexpected_error_occurred')}: $e",
          isError: true);
    } finally {
      setState(() => _isSubmitting = false);
    }
  }

  final ImagePicker picker = ImagePicker();
  Future<void> _pickImage() async {
    await showModalBottomSheet(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: Icon(Icons.camera_alt, color: Colors.black54),
                title: Text(tr('Take Picture'),
                    style: TextStyle(color: Colors.black54)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final XFile? pickedFile = await picker.pickImage(
                    source: ImageSource.camera,
                    maxWidth: 1024,
                    maxHeight: 1024,
                  );
                  await _handleImageSelection(pickedFile);
                },
              ),
              ListTile(
                leading: Icon(Icons.photo_library, color: Colors.black54),
                title: Text(tr('Select_from_Gallery').tr(),
                    style: TextStyle(color: Colors.black54)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final XFile? pickedFile = await picker.pickImage(
                    source: ImageSource.gallery,
                    maxWidth: 1024,
                    maxHeight: 1024,
                  );
                  await _handleImageSelection(pickedFile);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleImageSelection(XFile? pickedFile) async {
    if (pickedFile == null) {
      showAppMessageDialog(context,
          message: tr("No_image_selected"), isError: true);
      return;
    }

    File originalImageFile = File(pickedFile.path);
    File processedImageFile = originalImageFile;

    try {
      processedImageFile = await optimizeImage(originalImageFile);

      final bytes = await processedImageFile.readAsBytes();
      String base64Str = base64Encode(bytes);
      setState(() {
        _base64Image = base64Str;
        _fileName = processedImageFile.uri.pathSegments.last;
        if (_hasSubmitted) _validateCurrentStep();
      });
      if (processedImageFile.path != originalImageFile.path) {
        try {
          await processedImageFile.delete();
        } catch (e) {
          print('Error deleting temporary file: $e');
        }
      }
    } catch (e) {
      print("Error processing image: $e");
      showAppMessageDialog(context,
          message: tr("Failed_to_process_and_convert_image"), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stepWidget = _currentStep == 0 ? _buildStep0() : _buildStep1();

    return Scaffold(
      appBar: AppBar(
        title: Text(tr("Add Market Post (Step ${_currentStep + 1}/2)")),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          constraints: BoxConstraints(
            minHeight: MediaQuery.of(context).size.height,
          ),
          padding: EdgeInsets.all(16),
          child: stepWidget,
        ),
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final List<Color> gradientColors;

  const _GradientButton({
    Key? key,
    required this.text,
    required this.onPressed,
    this.gradientColors = const [
      Color.fromARGB(255, 29, 108, 92),
      Color.fromARGB(255, 29, 108, 92)
    ],
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final bool isEnabled = onPressed != null;
    final colors =
        isEnabled ? gradientColors : [Colors.grey[400]!, Colors.grey[400]!];

    return InkWell(
      onTap: onPressed,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            text,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
