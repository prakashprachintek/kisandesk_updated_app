import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import '../services/user_session.dart';
import 'fertilizer_model.dart';
import 'fertilizer_api_service.dart';
import 'fertilizer_details_screen.dart';
import 'fertilizer_ui.dart';
import 'my_fertilizer_orders_screen.dart';
import 'cart_screen.dart';
import 'cart_service.dart';
import '../../src/shared/presentation/widgets/app_message_dialog.dart';

import 'package:speech_to_text/speech_to_text.dart' as stt;

class FertilizerListScreen extends StatefulWidget {
  const FertilizerListScreen({Key? key}) : super(key: key);

  @override
  _FertilizerListScreenState createState() => _FertilizerListScreenState();
}

class _FertilizerListScreenState extends State<FertilizerListScreen> {
  late Future<FertilizerResponse> _fertilizerFuture;
  late Future<Cart> _cartFuture;
  List<Fertilizer> _fertilizers = [];
  List<Fertilizer> _filteredFertilizers = [];
  String _searchQuery = '';
  String _voiceText = "";
  Function(void Function())? _popupSetState;
  String _sortOrder = 'none';
  late String _farmerId;

  late stt.SpeechToText _speech;
  bool _isListening = false;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  String _selectedCategory = "";
  Timer? _searchDebounce;

  Map<String, int> _cartQuantities = {};

  @override
  void initState() {
    super.initState();
    _farmerId = UserSession.userId!;
    _fertilizerFuture = FertilizerApiService().fetchFertilizers();
    _cartFuture = CartService().getCart()..then((_) => _loadCartQuantities());

    _speech = stt.SpeechToText();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _showVoicePopup() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            _popupSetState = setStateDialog;
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 🔥 TOP BAR WITH BACK BUTTON
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back),
                        onPressed: () {
                          _stopListening();

                          // APPLY TEXT TO SEARCH
                          _searchController.text = _voiceText;
                          _filterFertilizers(_voiceText);
                        },
                      ),
                      Expanded(
                        child: Text(
                          "Listening...".tr(),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  const Icon(Icons.mic, size: 60, color: Colors.red),

                  const SizedBox(height: 20),

                  // Live text display
                  Text(
                    _voiceText.isEmpty ? "Speak_now...".tr() : _voiceText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: _voiceText.isEmpty ? Colors.grey : Colors.black,
                      fontWeight: FontWeight.w500,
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

  // Keeps available/popular products at the top of the list and pushes
  // out-of-stock products to the bottom, so shoppers see what they can
  // actually buy first. Within each stock bucket, more-sold products
  // (i.e. popular ones) rank higher.
  List<Fertilizer> _withAvailabilityFirst(List<Fertilizer> list) {
    final sorted = List<Fertilizer>.from(list);
    sorted.sort((a, b) {
      final aOut = a.availableQuantity <= 0;
      final bOut = b.availableQuantity <= 0;
      if (aOut != bOut) return aOut ? 1 : -1;
      final soldA = int.tryParse(a.soldQuantity) ?? 0;
      final soldB = int.tryParse(b.soldQuantity) ?? 0;
      return soldB.compareTo(soldA);
    });
    return sorted;
  }

  void _applyCategoryFilter() {
    if (_selectedCategory.isEmpty || _selectedCategory == "popular") {
      _filteredFertilizers = _withAvailabilityFirst(_fertilizers);
    } else {
      _filteredFertilizers = _withAvailabilityFirst(_fertilizers.where((f) {
        return f.category.toLowerCase() == _selectedCategory.toLowerCase();
      }).toList());
    }

    _applySort();
    setState(() {});
  }

  Widget _buildCategoryChip(String label, String value) {
    bool selected = _selectedCategory == value;

    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: kFertilizerBrandColor,
      backgroundColor: Colors.grey[200],
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.black,
        fontWeight: FontWeight.bold,
      ),
      onSelected: (_) {
        setState(() {
          _selectedCategory = value;
        });
        _applyCategoryFilter();
      },
    );
  }

  void _filterFertilizers(String query) {
    setState(() {
      _searchQuery = query;

      // Start from full list
      List<Fertilizer> temp = List.from(_fertilizers);

      // Apply search
      if (query.isNotEmpty) {
        temp = temp
            .where((f) =>
                f.productName.toLowerCase().contains(query.toLowerCase()))
            .toList();
      }

      // Apply category filter
      if (_selectedCategory.isNotEmpty) {
        temp = temp
            .where((f) =>
                f.category.toLowerCase() == _selectedCategory.toLowerCase())
            .toList();
      }

      // Apply sorting
      if (_sortOrder == 'ascending') {
        temp.sort((a, b) => a.discountedPrice.compareTo(b.discountedPrice));
      } else if (_sortOrder == 'descending') {
        temp.sort((a, b) => b.discountedPrice.compareTo(a.discountedPrice));
      } else {
        temp = _withAvailabilityFirst(temp);
      }

      _filteredFertilizers = temp;
    });
  }

  Future<void> _startListening() async {
    bool available = await _speech.initialize();

    if (available) {
      _showVoicePopup();

      setState(() => _isListening = true);

      _speech.listen(
        onResult: (result) {
          final text = result.recognizedWords;

          _voiceText = text;

          _popupSetState?.call(() {});

          _searchController.text = text;
          _filterFertilizers(text);

          if (result.finalResult) {
            Navigator.pop(context);
            setState(() => _isListening = false);
          }
        },
      );
    }
  }

  void _stopListening() {
    _speech.stop();

    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    setState(() => _isListening = false);
  }

  void _applySort() {
    if (_sortOrder == 'ascending') {
      _filteredFertilizers
          .sort((a, b) => a.discountedPrice.compareTo(b.discountedPrice));
    } else if (_sortOrder == 'descending') {
      _filteredFertilizers
          .sort((a, b) => b.discountedPrice.compareTo(a.discountedPrice));
    }
  }

  void _openSortBottomSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.arrow_upward),
              title: const Text('price_low_to_high').tr(),
              trailing: _sortOrder == 'ascending'
                  ? const Icon(Icons.check, color: Colors.green)
                  : null,
              onTap: () {
                setState(() {
                  _sortOrder = 'ascending';
                  _applySort();
                });
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.arrow_downward),
              title: const Text('price_high_to_low').tr(),
              trailing: _sortOrder == 'descending'
                  ? const Icon(Icons.check, color: Colors.green)
                  : null,
              onTap: () {
                setState(() {
                  _sortOrder = 'descending';
                  _applySort();
                });
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.clear),
              title: const Text('Clear_Sorting').tr(),
              trailing: _sortOrder == 'none'
                  ? const Icon(Icons.check, color: Colors.green)
                  : null,
              onTap: () {
                setState(() {
                  _sortOrder = 'none';
                  _filteredFertilizers = List.from(_fertilizers);
                });
                Navigator.pop(context);
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _loadCartQuantities() async {
    final cart = await CartService().getCart();
    final Map<String, int> quantities = {};

    for (var item in cart.items) {
      quantities[item.productId] = item.quantity;
    }

    if (mounted) {
      setState(() {
        _cartQuantities = quantities;
      });
    }
  }

  Future<void> _refreshCartState() async {
    setState(() {
      _cartFuture = CartService().getCart();
    });
    await _loadCartQuantities();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fertilizers',
                style: TextStyle(fontWeight: FontWeight.bold))
            .tr(),
        elevation: 0,
        actions: [
          FutureBuilder<Cart>(
            future: _cartFuture,
            builder: (context, snapshot) {
              int itemCount =
                  snapshot.hasData ? snapshot.data!.items.length : 0;

              return Stack(
                alignment: Alignment.topRight,
                children: [
                  IconButton(
                    icon: const Icon(Icons.shopping_cart),
                    tooltip: 'Cart'.tr(),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const CartScreen())),
                  ),
                  if (itemCount > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        constraints:
                            const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          '$itemCount',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined),
            tooltip: 'My_Orders'.tr(),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      MyFertilizerOrdersScreen(farmerId: _farmerId)),
            ),
          ),
        ],
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Column(
          children: [
            // SEARCH + SORT ROW
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  Expanded(
  child: TextField(
    controller: _searchController,
    focusNode: _searchFocus,

    onChanged: (value) {
      setState(() {}); // refresh clear icon immediately
      _searchDebounce?.cancel();
      _searchDebounce = Timer(const Duration(milliseconds: 300), () {
        _filterFertilizers(value);
      });
    },

    decoration: InputDecoration(
      hintText: 'Search_fertilizers...'.tr(),
      prefixIcon: const Icon(Icons.search),

      suffixIcon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ✅ CLEAR BUTTON
          if (_searchController.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close, color: Colors.black),
              onPressed: () {
                _searchDebounce?.cancel();
                _searchController.clear();

                setState(() {
                  _searchQuery = "";
                  _filteredFertilizers = List.from(_fertilizers);
                });
              },
            ),

          // 🎤 MIC BUTTON
          IconButton(
            icon: Icon(
              _isListening ? Icons.mic : Icons.mic_none,
              color: _isListening ? Colors.red : null,
            ),
            onPressed: () {
              if (_isListening) {
                _stopListening();
              } else {
                _startListening();
              }
            },
          ),
        ],
      ),

      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),
  ),
),
                  //const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.filter_list),
                    tooltip: 'Sort'.tr(),
                    onPressed: _openSortBottomSheet,
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: SizedBox(
                height: 45,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _buildCategoryChip("All".tr(), ""),
                    const SizedBox(width: 10),
                    _buildCategoryChip("Popular".tr(), "popular"),
                    const SizedBox(width: 10),
                    _buildCategoryChip("Herbicides".tr(), "herbicide"),
                    const SizedBox(width: 10),
                    _buildCategoryChip("Insecticides".tr(), "insecticide"),
                    const SizedBox(width: 10),
                    _buildCategoryChip("Rodenticides".tr(), "rodenticide"),
                    const SizedBox(width: 10),
                    _buildCategoryChip("Acaricides".tr(), "acaricide")
                  ],
                ),
              ),
            ),

            // PRODUCT LIST
            Expanded(
              child: FutureBuilder<FertilizerResponse>(
                future: _fertilizerFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  } else if (snapshot.hasError) {
                    return Center(child: Text("${'Error'.tr()}: ${snapshot.error}"));
                  } else if (!snapshot.hasData ||
                      snapshot.data!.results.isEmpty) {
                    return Center(child: const Text('No_fertilizers_found').tr());
                  }

                  _fertilizers = snapshot.data!.results;
                  if (_filteredFertilizers.isEmpty &&
                      _searchQuery.isEmpty &&
                      _selectedCategory.isEmpty &&
                      _sortOrder == 'none') {
                    _filteredFertilizers = _withAvailabilityFirst(_fertilizers);
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _filteredFertilizers.length,
                    itemBuilder: (context, index) {
                      final f = _filteredFertilizers[index];
                      final int currentQty = _cartQuantities[f.productId] ?? 0;
                      final bool isInCart = currentQty > 0;
                      final bool isOutOfStock = f.availableQuantity <= 0;

                      return GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  FertilizerDetailsScreen(fertilizer: f)),
                        ),
                        child: Card(
                          elevation: 4,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                  kFertilizerCardRadius)),
                          child: DecoratedBox(
                            decoration: fertilizerCardGradientDecoration(),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FertilizerProductImage(
                                  images: f.images,
                                  size: 120,
                                  borderRadius: 0,
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          f.productName,
                                          style: FertilizerTextStyles.cardTitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 6),
                                        FertilizerPriceRow(
                                          sellPrice: f.discountedPrice,
                                          mrpPrice: f.mrp,
                                          discountLabel: f.specialDiscount,
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Text(
                                              f.unit,
                                              style: FertilizerTextStyles
                                                  .caption,
                                            ),
                                            const Spacer(),
                                            if (f.availableStock <= 20)
                                              Text(
                                                f.availableStock <= 0
                                                    ? 'Out_of_stock'.tr()
                                                    : 'Only_X_left'.tr(
                                                        namedArgs: {
                                                          'count':
                                                              '${f.availableStock}'
                                                        }),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: f.availableStock <= 0
                                                      ? Colors.red
                                                      : Colors.orange[700],
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),

                                        // Main action buttons
                                        if (isOutOfStock)
                                          SizedBox(
                                            width: double.infinity,
                                            child: OutlinedButton(
                                              onPressed: null,
                                              child: Text('Out_of_stock'.tr(),
                                                  style: TextStyle(
                                                      color: Colors.grey)),
                                            ),
                                          )
                                        else if (!isInCart)
                                          // NOT IN CART → Show "Add" + "Buy Now" side by side
                                          Row(
                                            children: [
                                              // ADD TO CART BUTTON
                                              Expanded(
                                                child: ElevatedButton.icon(
                                                  onPressed: () async {
                                                    try {
                                                      final item = CartItem(
                                                        productId: f.productId,
                                                        quantity: 1,
                                                        totalValue:
                                                            f.discountedPrice,
                                                      );
                                                      await CartService()
                                                          .addToCart(item);
                                                      await _refreshCartState();

                                                      if (mounted) {
                                                        ScaffoldMessenger.of(
                                                                context)
                                                            .showSnackBar(
                                                          SnackBar(
                                                            content: Text(
                                                                'Added_to_cart'
                                                                    .tr()),
                                                            backgroundColor:
                                                                Colors.green,
                                                            duration:
                                                                const Duration(
                                                                    seconds:
                                                                        1),
                                                          ),
                                                        );
                                                      }
                                                    } catch (e) {
                                                      if (mounted) {
                                                        showAppMessageDialog(
                                                            context,
                                                            message:
                                                                "${tr('Failed')}: $e",
                                                            isError: true);
                                                      }
                                                    }
                                                  },
                                                  // icon: const Icon(Icons.add_shopping_cart, size: 20),
                                                  label: Text(
                                                      "Add_to_Cart".tr(),
                                                      style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold)),
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        kFertilizerBrandColor,
                                                    foregroundColor:
                                                        Colors.white,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        vertical: 14),
                                                    shape:
                                                        RoundedRectangleBorder(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        10)),
                                                  ),
                                                ),
                                              ),

                                              const SizedBox(width: 12),

                                              // BUY NOW BUTTON (Orange, with lightning icon)
                                              Expanded(
                                                child: ElevatedButton.icon(
                                                  onPressed: () {
                                                    Navigator.push(
                                                      context,
                                                      MaterialPageRoute(
                                                          builder: (_) =>
                                                              FertilizerDetailsScreen(
                                                                  fertilizer:
                                                                      f)),
                                                    );
                                                  },
                                                  // icon: const Icon(Icons.flash_on, size: 22), // Lightning = fast buy
                                                  label: Text("Buy_Now".tr(),
                                                      style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold)),
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        Colors.orange.shade700,
                                                    foregroundColor:
                                                        Colors.white,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        vertical: 14),
                                                    shape:
                                                        RoundedRectangleBorder(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        10)),
                                                    elevation: 3,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          )
                                        else
                                          // Already in cart — full-width quantity stepper
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: kFertilizerBrandColor
                                                  .withOpacity(0.1),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                  color: kFertilizerBrandColor),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                IconButton(
                                                  icon: const Icon(
                                                      Icons
                                                          .remove_circle_outline,
                                                      color: Colors.red,
                                                      size: 28),
                                                  onPressed: () async {
                                                    final newQty =
                                                        currentQty - 1;
                                                    if (newQty <= 0) {
                                                      await CartService()
                                                          .removeFromCart(
                                                              f.productId);
                                                    } else {
                                                      await CartService()
                                                          .updateQuantity(
                                                              f.productId,
                                                              newQty);
                                                    }
                                                    await _refreshCartState();
                                                  },
                                                ),
                                                Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 28),
                                                  child: Text('$currentQty',
                                                      style: const TextStyle(
                                                          fontSize: 20,
                                                          fontWeight:
                                                              FontWeight.bold)),
                                                ),
                                                IconButton(
                                                  icon: const Icon(
                                                      Icons.add_circle_outline,
                                                      color: Colors.green,
                                                      size: 28),
                                                  onPressed: currentQty <
                                                          f.availableQuantity
                                                      ? () async {
                                                          await CartService()
                                                              .updateQuantity(
                                                                  f.productId,
                                                                  currentQty +
                                                                      1);
                                                          await _refreshCartState();
                                                        }
                                                      : null,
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
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
