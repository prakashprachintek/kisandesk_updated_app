import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../src/shared/presentation/widgets/app_message_dialog.dart';
import '../services/api_config.dart';
import '../services/user_session.dart';
import 'fpo_agro_partner_home_page.dart';
import 'sales_entry_model.dart';
import 'searchable_dropdown_field.dart';

/// Thrown by [_AddSalesEntryPageState._createNewFarmer] when the backend
/// rejects the new-farmer creation itself (e.g. "phone already registered")
/// — distinct from a network failure, so `_submit`'s catch block can show
/// the server's actual message instead of a generic connectivity error.
class _FarmerCreationFailure implements Exception {
  final String message;
  _FarmerCreationFailure(this.message);
}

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

class _ProductLine {
  final TextEditingController productController = TextEditingController();
  final TextEditingController quantityController = TextEditingController();
  final TextEditingController amountController = TextEditingController();
  ProductLookupResult? selectedProduct;

  void dispose() {
    productController.dispose();
    quantityController.dispose();
    amountController.dispose();
  }
}

/// Form for an FPO/Agro Partner to log a new daily-sales entry — one
/// farmer (picked via search, or added new on the spot) and one or more
/// products sold to them.
class AddSalesEntryPage extends StatefulWidget {
  const AddSalesEntryPage({super.key});

  @override
  State<AddSalesEntryPage> createState() => _AddSalesEntryPageState();
}

class _AddSalesEntryPageState extends State<AddSalesEntryPage> {
  final _formKey = GlobalKey<FormState>();
  final _farmerFieldController = TextEditingController();

  FarmerLookupResult? _selectedFarmer;

  bool _isSubmitting = false;

  static const _kPaymentModes = ['Cash', 'Credit'];
  String _paymentMode = 'Cash';
  final _discountController = TextEditingController();
  final _creditAmountController = TextEditingController();
  final _billNumberController = TextEditingController();

  final List<_ProductLine> _productLines = [_ProductLine()];

  // The store's product catalog is a bounded list (fetched with
  // pageSize: 100, no search/currentPage) rather than something searched
  // per-keystroke on the backend — loaded once here and filtered locally,
  // which is both simpler and faster for a dropdown of this size.
  List<ProductLookupResult> _allProducts = [];

  // _searchProducts awaits this before filtering, so a search triggered
  // while the initial fetch is still in flight (e.g. the user starts
  // typing the moment the form opens) waits for real data instead of
  // matching against a still-empty list and never getting a second
  // chance to search again.
  late final Future<void> _productsLoadFuture;

  @override
  void initState() {
    super.initState();
    _productsLoadFuture = _loadAllProducts();
  }

  @override
  void dispose() {
    _farmerFieldController.dispose();
    _discountController.dispose();
    _creditAmountController.dispose();
    _billNumberController.dispose();
    for (final line in _productLines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _loadAllProducts() async {
    final storeId = UserSession.partnerStoreId;
    if (storeId == null || storeId.isEmpty) return;

    try {
      final response = await http.post(
        Uri.parse("${KD.api}/fertilizer/fetch_fertilizer_list_new"),
        headers: KD.headers,
        body: jsonEncode({
          "pageSize": 100,
          "storeId": storeId,
          "userId": UserSession.partnerAdminUserId ?? "",
          "userType": UserSession.partnerUserType ?? "",
        }),
      );
      final data = jsonDecode(response.body);
      if (data["status"] == "success") {
        final wrapper =
            (data["results"] as List<dynamic>?)?.first as Map<String, dynamic>?;
        final products = (wrapper?["data"] as List<dynamic>? ?? [])
            .map((e) => ProductLookupResult.fromJson(e as Map<String, dynamic>))
            .toList();
        if (mounted) setState(() => _allProducts = products);
      }
    } catch (_) {
      // Leave _allProducts empty — the product field will just show no
      // matches until the next retry (e.g. reopening the form).
    }
  }

  Future<List<FarmerLookupResult>> _searchFarmers(String query) async {
    const url = "${KD.api}/user/search_farmers";
    final body = jsonEncode({"search": query});
    debugPrint('[AddSalesEntry] REQUEST POST $url\nheaders: ${KD.headers}\nbody: $body');

    final response = await http.post(
      Uri.parse(url),
      headers: KD.headers,
      body: body,
    );

    debugPrint(
      '[AddSalesEntry] RESPONSE ${response.statusCode}\nbody: ${response.body}',
    );

    Map<String, dynamic>? data;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {
      // Non-JSON response body — data stays null, treated as no results below.
    }

    if (data?["status"] == "success") {
      return (data?["results"] as List<dynamic>? ?? [])
          .map((e) => FarmerLookupResult.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    return [];
  }

  /// Creates the walk-in farmer via `user/insert_user` (name + phone +
  /// village, the rest of that endpoint's fields left blank — this is a
  /// partner logging a quick offline sale, not the full farmer self-signup
  /// flow) and resolves the id `book_fertilizer` needs afterward. The
  /// response hands the new record's id straight back as top-level
  /// "userId" (confirmed against a real response), so no follow-up lookup
  /// is needed.
  Future<FarmerLookupResult> _createNewFarmer({
    required String phone,
    required String name,
    required String village,
  }) async {
    const url = "${KD.api}/user/insert_user";
    final body = jsonEncode({
      "fullName": name,
      "phoneNumber": phone,
      "address": village,
      "pincode": "",
      "district": "",
      "taluka": "",
      "village": village,
      "gender": "",
      "dob": "",
      "isLabour": "",
      "workCategory": "",
      "workSubCategory": [],
    });
    debugPrint('[AddSalesEntry] REQUEST POST $url\nheaders: ${KD.headers}\nbody: $body');

    final insertResponse = await http.post(
      Uri.parse(url),
      headers: KD.headers,
      body: body,
    );

    debugPrint(
      '[AddSalesEntry] RESPONSE ${insertResponse.statusCode}\nbody: ${insertResponse.body}',
    );

    Map<String, dynamic>? insertData;
    try {
      final decoded = jsonDecode(insertResponse.body);
      if (decoded is Map<String, dynamic>) insertData = decoded;
    } catch (_) {
      // Non-JSON response body — insertData stays null, handled below.
    }

    final userId = insertData?["userId"]?.toString();
    if (insertResponse.statusCode != 200 ||
        insertData?["status"] != "success" ||
        userId == null ||
        userId.isEmpty) {
      throw _FarmerCreationFailure(
        insertData?["message"]?.toString() ?? tr('Update_failed'),
      );
    }

    return FarmerLookupResult(
      id: userId,
      name: name,
      phone: phone,
      village: village,
    );
  }

  Future<List<ProductLookupResult>> _searchProducts(String query) async {
    await _productsLoadFuture;
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return _allProducts;
    return _allProducts.where((p) => p.name.toLowerCase().contains(q)).toList();
  }

  /// Pre-fills a line's amount from the selected product's sell price ×
  /// quantity, whenever both are known — the partner can still overwrite
  /// it by hand afterward (e.g. a negotiated price), this is just a
  /// convenient default instead of requiring it be typed every time.
  /// Does not call setState itself so callers can batch it with their own
  /// state change (e.g. setting selectedProduct) into a single rebuild.
  void _recalculateAmount(_ProductLine line) {
    final price = line.selectedProduct?.price;
    final quantity = double.tryParse(line.quantityController.text.trim());
    if (price != null && quantity != null) {
      line.amountController.text = (price * quantity).round().toString();
    }
  }

  double get _totalAmount {
    double sum = 0;
    for (final line in _productLines) {
      sum += double.tryParse(line.amountController.text.trim()) ?? 0;
    }
    return sum;
  }

  double get _discount => double.tryParse(_discountController.text.trim()) ?? 0;

  // Credit only reduces what's payable now when Credit mode is actually
  // selected — if the partner types a number then switches back to Cash,
  // it shouldn't silently keep discounting the total.
  double get _creditAmount => _paymentMode == 'Credit'
      ? (double.tryParse(_creditAmountController.text.trim()) ?? 0)
      : 0;

  double get _totalPayableAmount {
    final payable = _totalAmount - _discount - _creditAmount;
    return payable < 0 ? 0 : payable;
  }

  // Guards "Add another product" so the partner fills in the current
  // line before starting a new one, instead of leaving several blank
  // lines open at once.
  bool get _canAddAnotherProduct {
    final line = _productLines.last;
    final hasProduct = line.selectedProduct != null ||
        line.productController.text.trim().isNotEmpty;
    final hasQuantity = line.quantityController.text.trim().isNotEmpty;
    final hasAmount = line.amountController.text.trim().isNotEmpty;
    return hasProduct && hasQuantity && hasAmount;
  }

  bool get _isFormValid {
    if (_selectedFarmer == null) return false;

    if (_billNumberController.text.trim().isEmpty) return false;

    for (final line in _productLines) {
      final hasProduct = line.selectedProduct != null ||
          line.productController.text.trim().isNotEmpty;
      final hasQuantity = line.quantityController.text.trim().isNotEmpty;
      final hasAmount = line.amountController.text.trim().isNotEmpty;
      if (!hasProduct || !hasQuantity || !hasAmount) return false;
    }

    if (_paymentMode == 'Credit') {
      final creditText = _creditAmountController.text.trim();
      if (creditText.isNotEmpty) {
        final credit = double.tryParse(creditText);
        if (credit == null || credit > _totalAmount) return false;
      }
    }

    final discountText = _discountController.text.trim();
    if (discountText.isNotEmpty) {
      final discount = double.tryParse(discountText);
      if (discount == null || discount > _totalAmount) return false;
    }

    return true;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    // book_fertilizer needs a real farmer account id and real product
    // catalog ids — it books against existing records, it doesn't create
    // them. A picked search result already has one; "Add as new farmer"
    // is resolved into one (via the new-farmer dialog, which calls
    // _createNewFarmer) before it ever becomes the selected farmer here.
    // Products still have to come from the catalog search, though — a
    // free-typed product name has no id this API can accept, so that case
    // is still blocked here with a clear message.
    final farmer = _selectedFarmer;
    final hasResolvedProducts =
        _productLines.every((line) => line.selectedProduct != null);
    if (farmer == null || !hasResolvedProducts) {
      await showAppMessageDialog(
        context,
        message: tr('Please_select_an_existing_farmer_and_products'),
        isError: true,
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      // Net billed amount (before what's paid now vs put on credit).
      final billedAmount = _totalAmount - _discount;

      final payload = {
        "userId": farmer.id,
        "loggedInId": UserSession.partnerAdminUserId ?? "",
        "products": _productLines
            .map((line) => {
                  "id": line.selectedProduct!.id,
                  "quantity":
                      int.tryParse(line.quantityController.text.trim()) ?? 0,
                })
            .toList(),
        "amount": billedAmount.round(),
        "status": "Completed",
        "orderMode": "Offline",
        "discount": _discount.round(),
        "paymentMode": _paymentMode,
        "amountPaid": _totalPayableAmount.round(),
        "creditAmount": _creditAmount.round(),
        "billNumber": _billNumberController.text.trim(),
      };

      const url = "${KD.api}/fertilizer/book_fertilizer";
      debugPrint(
        '[AddSalesEntry] REQUEST POST $url\n'
        'headers: ${KD.headers}\n'
        'body: ${jsonEncode(payload)}',
      );

      final response = await http.post(
        Uri.parse(url),
        headers: KD.headers,
        body: jsonEncode(payload),
      );

      debugPrint(
        '[AddSalesEntry] RESPONSE ${response.statusCode}\n'
        'body: ${response.body}',
      );

      // The server responding at all — even with an error status, or a
      // body that isn't valid JSON (an HTML error page, an empty body on
      // a 5xx, etc.) — is a *server-side* outcome, not a connectivity
      // failure, and should show whatever message it actually gave
      // (falling back to a generic one only if it didn't) rather than
      // being funneled into the network-error message below. Only a
      // genuinely failed request (DNS/socket/timeout — the request never
      // got a response to parse in the first place) belongs in the catch
      // block below.
      Map<String, dynamic>? data;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {
        // Non-JSON response body — data stays null, handled below.
      }
      if (!mounted) return;

      if (response.statusCode == 200 && data?["status"] == "success") {
        await showAppMessageDialog(
          context,
          title: tr('Success'),
          message: tr('Sales_entry_added_successfully'),
        );
        if (!mounted) return;
        Navigator.pop(context);
      } else {
        // A 5xx means the server itself failed (e.g. the observed 502
        // Bad Gateway — nginx couldn't reach the backend) before it ever
        // got a chance to produce a real JSON body with a "message", so
        // data?["message"] is naturally empty here — that's a distinct,
        // worth-naming case from a normal "failed" JSON response (like
        // the "Bill number already added" one), not just a fallback to
        // the generic Update_failed text.
        final message = data?["message"]?.toString() ??
            (response.statusCode >= 500
                ? tr('Server_error,_please_try_again_later')
                : tr('Update_failed'));
        await showAppMessageDialog(context, message: message, isError: true);
      }
    } catch (e) {
      debugPrint('[AddSalesEntry] EXCEPTION $e');
      if (!mounted) return;
      await showAppMessageDialog(
        context,
        message: tr('Please_check_your_internet_connection'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(
          tr('Add_Sales_Entry'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchableDropdownField<FarmerLookupResult>(
                  label: tr('Farmer_Name_or_Phone'),
                  controller: _farmerFieldController,
                  search: _searchFarmers,
                  displayText: (f) => '${f.name} (${f.phone})',
                  subtitleText: (f) => f.phone,
                  onSelected: (f) {
                    setState(() => _selectedFarmer = f);
                  },
                  onQueryChanged: () {
                    if (_selectedFarmer != null) {
                      setState(() => _selectedFarmer = null);
                    }
                  },
                  validator: (v) {
                    if (v == null || v.trim().isEmpty || _selectedFarmer == null) {
                      return tr('Please_select_a_farmer');
                    }
                    return null;
                  },
                  extraOptionsBuilder: (query, hasResults, close) {
                    if (query.trim().isEmpty || hasResults) return const [];
                    return [
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.person_add_alt_1,
                            color: kFpoBrandColor),
                        title: Text(
                          tr('Add_as_new_farmer',
                              namedArgs: {'name': query.trim()}),
                        ),
                        onTap: () async {
                          // The query is whatever the partner searched by —
                          // digits (a phone number, however many — could be
                          // a mistyped 11-digit number, still not a name) or
                          // a name. Either way, carry it straight into the
                          // matching field in the new-farmer popup instead
                          // of making them retype it.
                          final trimmedQuery = query.trim();
                          final isPhoneQuery =
                              RegExp(r'^\d+$').hasMatch(trimmedQuery);
                          close();
                          final created = await showDialog<FarmerLookupResult>(
                            context: context,
                            builder: (_) => _NewFarmerDialog(
                              initialPhone: isPhoneQuery ? trimmedQuery : '',
                              initialName: isPhoneQuery ? '' : trimmedQuery,
                              onCreate: (phone, name, village) =>
                                  _createNewFarmer(
                                phone: phone,
                                name: name,
                                village: village,
                              ),
                            ),
                          );
                          if (created != null && mounted) {
                            setState(() {
                              _selectedFarmer = created;
                              _farmerFieldController.text =
                                  '${created.name} (${created.phone})';
                            });
                          }
                        },
                      ),
                    ];
                  },
                ),
                const SizedBox(height: 14),
                Text(
                  tr('Products'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                for (int i = 0; i < _productLines.length; i++)
                  _buildProductLine(i),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _canAddAnotherProduct
                        ? () =>
                            setState(() => _productLines.add(_ProductLine()))
                        : null,
                    icon: Icon(Icons.add,
                        color: _canAddAnotherProduct
                            ? kFpoBrandColor
                            : Colors.grey),
                    label: Text(
                      tr('Add_another_product'),
                      style: TextStyle(
                          color: _canAddAnotherProduct
                              ? kFpoBrandColor
                              : Colors.grey),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      visualDensity: VisualDensity.compact,
                      side: BorderSide(
                          color: _canAddAnotherProduct
                              ? kFpoBrandColor
                              : Colors.grey),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tr('Payment_Mode'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
                Row(
                  children: _kPaymentModes.map((mode) {
                    return Expanded(
                      child: RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        activeColor: kFpoBrandColor,
                        title: Text(tr(mode)),
                        value: mode,
                        groupValue: _paymentMode,
                        onChanged: (v) =>
                            setState(() => _paymentMode = v ?? 'Cash'),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _billNumberController,
                  decoration: _fieldDecoration(tr('Bill_Number')),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? tr('Please_enter_a_bill_number')
                      : null,
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_paymentMode == 'Credit') ...[
                      Expanded(
                        child: TextFormField(
                          controller: _creditAmountController,
                          decoration: _fieldDecoration(tr('Credit_Amount')),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          onChanged: (_) => setState(() {}),
                          validator: (v) {
                            final credit = double.tryParse((v ?? '').trim());
                            if (credit != null && credit > _totalAmount) {
                              return tr(
                                  'Credit_amount_cannot_exceed_total_amount');
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: TextFormField(
                        controller: _discountController,
                        decoration: _fieldDecoration(tr('Discount')),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        onChanged: (_) => setState(() {}),
                        validator: (v) {
                          final discount = double.tryParse((v ?? '').trim());
                          if (discount != null && discount > _totalAmount) {
                            return tr('Discount_cannot_exceed_total_amount');
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('Total_Amount'),
                        style: const TextStyle(fontSize: 14)),
                    Text(
                      '₹${_totalAmount.toStringAsFixed(0)}',
                      style: const TextStyle(fontSize: 14),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr('Total_Payable_Amount'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '₹${_totalPayableAmount.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: kFpoBrandColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: (_isSubmitting || !_isFormValid) ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kFpoBrandColor,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : Text(
                          tr('submit'),
                          style: const TextStyle(color: Colors.white),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProductLine(int index) {
    final line = _productLines[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F8F6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_productLines.length > 1)
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                icon: const Icon(Icons.close, size: 20, color: Colors.red),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                  _productLines.removeAt(index).dispose();
                }),
              ),
            ),
          SearchableDropdownField<ProductLookupResult>(
            label: tr('Product'),
            controller: line.productController,
            search: _searchProducts,
            displayText: (p) => p.name,
            subtitleText: (p) => p.packSize > 0
                ? '${p.packSize.toStringAsFixed(0)} ${p.unit}'
                : null,
            onSelected: (p) {
              setState(() {
                line.selectedProduct = p;
                _recalculateAmount(line);
              });
            },
            onQueryChanged: () {
              if (line.selectedProduct != null) {
                setState(() => line.selectedProduct = null);
              }
            },
            validator: (v) => v == null || v.trim().isEmpty
                ? tr('Please_enter_product')
                : null,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: line.quantityController,
                  decoration: _fieldDecoration(tr('quantity')),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() => _recalculateAmount(line)),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? tr('Please_enter_a_quantity')
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: line.amountController,
                  decoration: _fieldDecoration(tr('Amount')),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? tr('Please_enter_an_amount')
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Popup for entering a walk-in farmer's phone/name/village and creating
/// the account immediately (via the `onCreate` callback, which calls
/// `user/insert_user`) — pops with the resulting [FarmerLookupResult] so
/// the caller can select it straight into the sales-entry form, the same
/// way picking an existing farmer from search would.
class _NewFarmerDialog extends StatefulWidget {
  final String initialPhone;
  final String initialName;
  final Future<FarmerLookupResult> Function(
      String phone, String name, String village) onCreate;

  const _NewFarmerDialog({
    required this.initialPhone,
    required this.initialName,
    required this.onCreate,
  });

  @override
  State<_NewFarmerDialog> createState() => _NewFarmerDialogState();
}

class _NewFarmerDialogState extends State<_NewFarmerDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _phoneController = TextEditingController(text: widget.initialPhone);
  late final _nameController = TextEditingController(text: widget.initialName);
  final _villageController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _phoneController.dispose();
    _nameController.dispose();
    _villageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    try {
      final farmer = await widget.onCreate(
        _phoneController.text.trim(),
        _nameController.text.trim(),
        _villageController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(farmer);
    } catch (e) {
      if (!mounted) return;
      await showAppMessageDialog(
        context,
        message: e is _FarmerCreationFailure
            ? e.message
            : tr('Please_check_your_internet_connection'),
        isError: true,
      );
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(tr('Add_New_Farmer')),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _phoneController,
                decoration: _fieldDecoration(tr('New_Farmer_Phone')),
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
                controller: _nameController,
                decoration: _fieldDecoration(tr('New_Farmer_Name')),
                textCapitalization: TextCapitalization.words,
                validator: (v) => v == null || v.trim().isEmpty
                    ? tr('Please_enter_farmer_name')
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _villageController,
                decoration: _fieldDecoration(tr('New_Farmer_Village')),
                textCapitalization: TextCapitalization.words,
                validator: (v) => v == null || v.trim().isEmpty
                    ? tr('Please_enter_village')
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
