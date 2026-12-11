import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import '../services/user_session.dart';
import 'fertilizer_model.dart';
import 'fertilizer_api_service.dart';
import 'fertilizer_details_screen.dart';
import 'delivery_pincode.dart';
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
  /// Current cart, kept in memory so the cart bar and badges never blank
  /// out while a write is in flight.
  Cart _cart = Cart(items: [], totalCartValue: 0);

  /// Cart writes run one after another: tapping ADD on several products
  /// quickly used to race (each read-modify-write lost the others).
  Future<void> _cartOps = Future.value();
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
    _reloadCart();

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

  static const List<_FertilizerCategory> _categories = [
    _FertilizerCategory(
        'All', '', Icons.grid_view_rounded, Color(0xFF00897B)),
    _FertilizerCategory(
        'Herbicides', 'herbicide', Icons.grass, Color(0xFF43A047)),
    _FertilizerCategory(
        'Insecticides', 'insecticide', Icons.bug_report, Color(0xFF8E24AA)),
    _FertilizerCategory(
        'Fertilizers', 'fertilizer', Icons.eco, Color(0xFFF9A825)),
    _FertilizerCategory(
        'Acaricides', 'acaricide', Icons.pest_control, Color(0xFF1E88E5)),
  ];

  /// Colour of a product's category (for its tile tint); brand teal when
  /// the category isn't one of the chips.
  static Color colorForCategory(String category) {
    final n = _normCategory(category);
    for (final c in _categories) {
      if (c.value.isNotEmpty && n.contains(c.value)) return c.color;
    }
    return _categories.first.color;
  }

  /// "Fertilizers" / "fertiliser" / "Fertilizer" all compare equal.
  static String _normCategory(String c) {
    var s = c.trim().toLowerCase().replaceAll('fertilis', 'fertiliz');
    if (s.endsWith('s')) s = s.substring(0, s.length - 1);
    return s;
  }

  /// Single place that turns search + category + sort into the grid list.
  /// Every store's listing stays, but when several stores sell the same
  /// product only the cheapest (in-stock first) keeps its place; the
  /// pricier duplicates move to the bottom, cheapest first.
  static List<Fertilizer> _cheapestFirst(List<Fertilizer> all) {
    bool better(Fertilizer a, Fertilizer b) {
      final aIn = a.availableQuantity > 0, bIn = b.availableQuantity > 0;
      if (aIn != bIn) return aIn;
      return a.discountedPrice < b.discountedPrice;
    }

    final best = <String, Fertilizer>{};
    for (final f in all) {
      final key = f.productId.isNotEmpty ? f.productId : f.id;
      final cur = best[key];
      if (cur == null || better(f, cur)) best[key] = f;
    }
    final primary = <Fertilizer>[];
    final duplicates = <Fertilizer>[];
    for (final f in all) {
      final key = f.productId.isNotEmpty ? f.productId : f.id;
      (identical(best[key], f) ? primary : duplicates).add(f);
    }
    duplicates.sort((a, b) => a.discountedPrice.compareTo(b.discountedPrice));
    return [...primary, ...duplicates];
  }

  void _recompute() {
    final query = _searchQuery.trim().toLowerCase();
    var temp = _fertilizers.where((f) {
      if (query.isNotEmpty && !f.productName.toLowerCase().contains(query)) {
        return false;
      }
      if (_selectedCategory.isNotEmpty) {
        return _normCategory(f.category) == _normCategory(_selectedCategory);
      }
      return true;
    }).toList();

    if (_sortOrder == 'ascending') {
      temp.sort((a, b) => a.discountedPrice.compareTo(b.discountedPrice));
    } else if (_sortOrder == 'descending') {
      temp.sort((a, b) => b.discountedPrice.compareTo(a.discountedPrice));
    } else {
      temp = _cheapestFirst(_withAvailabilityFirst(temp));
    }
    _filteredFertilizers = temp;
  }

  void _selectCategory(String value) {
    setState(() {
      _selectedCategory = value;
      _recompute();
    });
  }

  void _filterFertilizers(String query) {
    setState(() {
      _searchQuery = query;
      _recompute();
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
                  _recompute();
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
                  _recompute();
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
                  _recompute();
                });
                Navigator.pop(context);
              },
            ),
          ],
        );
      },
    );
  }

  int get _cartCount => _cart.items.fold<int>(0, (s, i) => s + i.quantity);

  Future<void> _reloadCart() async {
    final cart = await CartService().getCart();
    if (!mounted) return;
    setState(() {
      _cart = cart;
      _cartQuantities = {
        for (final item in cart.items) item.key: item.quantity,
      };
    });
  }

  /// Queues [op] behind any cart write still running, then reloads.
  Future<void> _runCartOp(Future<void> Function() op) {
    final next = _cartOps.then((_) => op()).then((_) => _reloadCart());
    _cartOps = next.catchError((_) {});
    return next;
  }

  // ─── Cart actions ────────────────────────────────────────────────────

  Future<void> _addToCart(Fertilizer f) async {
    // First add with no delivery address yet: ask where to deliver.
    if (!await DeliveryPincode.ensure(context) || !mounted) return;
    // Show the stepper immediately; the queued write catches up.
    setState(() => _cartQuantities[f.cartKey] =
        (_cartQuantities[f.cartKey] ?? 0) + 1);
    try {
      await _runCartOp(() => CartService().addToCart(CartItem(
            productId: f.productId,
            storeId: f.storeId,
            quantity: 1,
            unitPrice: f.discountedPrice,
            totalValue: f.discountedPrice,
          )));
    } catch (e) {
      await _reloadCart();
      if (mounted) {
        showAppMessageDialog(context,
            message: "${tr('Failed')}: $e", isError: true);
      }
    }
  }

  Future<void> _changeQty(Fertilizer f, int newQty) async {
    setState(() => _cartQuantities[f.cartKey] = newQty < 0 ? 0 : newQty);
    await _runCartOp(() => newQty <= 0
        ? CartService().removeFromCart(f.cartKey)
        : CartService().updateQuantity(f.cartKey, newQty));
  }

  void _openDetails(Fertilizer f) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => FertilizerDetailsScreen(fertilizer: f)),
    );
    // The details screen can add to the cart too.
    if (mounted) _reloadCart();
  }

  void _openCart() async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const CartScreen()));
    if (mounted) _reloadCart();
  }

  // ─── Build ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kPageBg,
      bottomNavigationBar: _buildCartBar(),
      appBar: AppBar(
        title: const Text('Agri_Inputs',
                style: TextStyle(fontWeight: FontWeight.bold))
            .tr(),
        elevation: 0,
        backgroundColor: _kHeaderTop,
        actions: [
          IconButton(
            tooltip: 'Cart'.tr(),
            onPressed: _openCart,
            icon: Badge(
              isLabelVisible: _cartCount > 0,
              label: Text('$_cartCount'),
              backgroundColor: Colors.orange.shade700,
              child: const Icon(Icons.shopping_cart_outlined),
            ),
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
            _buildHeader(),
            Expanded(
              child: FutureBuilder<FertilizerResponse>(
                future: _fertilizerFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  } else if (snapshot.hasError) {
                    return Center(
                        child: Text("${'Error'.tr()}: ${snapshot.error}"));
                  } else if (!snapshot.hasData ||
                      snapshot.data!.results.isEmpty) {
                    return Center(
                        child: const Text('No_fertilizers_found').tr());
                  }

                  if (!identical(_fertilizers, snapshot.data!.results)) {
                    _fertilizers = snapshot.data!.results;
                    _recompute();
                  }

                  return _buildGrid();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Gradient header: search + sort on top, category chips under it.
  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_kHeaderTop, _kHeaderBottom],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSearchBar(),
          _buildCategoryChips(),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 38,
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                textAlignVertical: TextAlignVertical.center,
                onChanged: (value) {
                  setState(() {}); // refresh clear icon immediately
                  _searchDebounce?.cancel();
                  _searchDebounce =
                      Timer(const Duration(milliseconds: 300), () {
                    _filterFertilizers(value);
                  });
                },
                decoration: InputDecoration(
                  hintText: 'Search_fertilizers...'.tr(),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: EdgeInsets.zero,
                  prefixIcon: const Icon(Icons.search, color: Colors.black54),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_searchController.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.close,
                              size: 20, color: Colors.black54),
                          onPressed: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            _filterFertilizers('');
                          },
                        ),
                      IconButton(
                        icon: Icon(
                          _isListening ? Icons.mic : Icons.mic_none,
                          color: _isListening
                              ? Colors.red
                              : kFertilizerBrandColor,
                        ),
                        onPressed: () => _isListening
                            ? _stopListening()
                            : _startListening(),
                      ),
                    ],
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Material(
            color: _sortOrder == 'none' ? Colors.white24 : _kAccent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _openSortBottomSheet,
              child: SizedBox(
                width: 38,
                height: 38,
                child: Tooltip(
                  message: 'Sort'.tr(),
                  child: const Icon(Icons.sort_rounded, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Horizontal, colour-coded category tabs under the search bar: icon on
  /// top, name below.
  Widget _buildCategoryChips() {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        itemCount: _categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 2),
        itemBuilder: (context, i) {
          final c = _categories[i];
          final selected = _selectedCategory == c.value;
          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _selectCategory(c.value),
            child: SizedBox(
              width: 64,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? c.color : Colors.white,
                      border: Border.all(
                          color: selected ? Colors.white : Colors.transparent,
                          width: 2),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.18),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Icon(c.icon,
                        size: 18, color: selected ? Colors.white : c.color),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    c.label.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      color: selected ? Colors.white : Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 2),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 3,
                    width: selected ? 24 : 0,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(2),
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

  Widget _buildGrid() {
    if (_filteredFertilizers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('No_matching_products'.tr(),
              textAlign: TextAlign.center,
              style: FertilizerTextStyles.caption),
        ),
      );
    }

    Widget tile(int index) {
      final f = _filteredFertilizers[index];
      return _FertilizerGridCard(
        fertilizer: f,
        quantity: _cartQuantities[f.cartKey] ?? 0,
        onTap: () => _openDetails(f),
        onAdd: () => _addToCart(f),
        onChangeQty: (q) => _changeQty(f, q),
      );
    }

    // Two tiles per row, each row only as tall as its taller tile — a
    // fixed-height grid left empty space under products without a
    // discount line or stock note.
    final rowCount = (_filteredFertilizers.length + 1) ~/ 2;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
      itemCount: rowCount,
      itemBuilder: (context, row) {
        final left = row * 2;
        final right = left + 1;
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: tile(left)),
              const SizedBox(width: 12),
              Expanded(
                child: right < _filteredFertilizers.length
                    ? tile(right)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCartBar() {
    final count = _cartCount;
    if (count == 0) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(16),
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: kFertilizerBrandColor.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.shopping_basket_outlined,
                      color: kFertilizerBrandColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'X_items'.tr(namedArgs: {'count': '$count'}),
                        style: const TextStyle(
                            fontSize: 12.5, color: Colors.black54),
                      ),
                      Text(
                        '₹${_cart.totalCartValue.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: _openCart,
                  icon: const Icon(Icons.shopping_cart_outlined, size: 20),
                  label: Text('View_cart'.tr(),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kAccent,
                    foregroundColor: Colors.white,
                    // The app theme makes ElevatedButtons full-width
                    // (Size.fromHeight) — inside this Row that's an
                    // unbounded width and the whole bar fails to lay out.
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Listing palette: deep green → teal header, warm cream page, orange
// accent for actions, and a colour per category.
const Color _kHeaderTop = Color(0xFF14634F);
const Color _kHeaderBottom = Color(0xFF1F9A74);
const Color _kPageBg = Color(0xFFF6F8F1);
const Color _kAccent = Color(0xFFF57C00);
const Color _kPrice = Color(0xFF14634F);

class _FertilizerCategory {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _FertilizerCategory(this.label, this.value, this.icon, this.color);
}

/// Grid tile: image with the ADD / quantity control overlapping its bottom
/// edge, then price badge, savings, name and pack size.
class _FertilizerGridCard extends StatelessWidget {
  final Fertilizer fertilizer;
  final int quantity;
  final VoidCallback onTap;
  final VoidCallback onAdd;
  final ValueChanged<int> onChangeQty;

  const _FertilizerGridCard({
    required this.fertilizer,
    required this.quantity,
    required this.onTap,
    required this.onAdd,
    required this.onChangeQty,
  });

  @override
  Widget build(BuildContext context) {
    final f = fertilizer;
    final outOfStock = f.availableQuantity <= 0;
    final saving = f.mrp - f.sell;
    final tint = _FertilizerListScreenState.colorForCategory(f.category);
    final offPct = f.mrp > 0 ? (saving * 100 / f.mrp).round() : 0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF14634F).withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // IMAGE + ADD
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          tint.withValues(alpha: 0.16),
                          tint.withValues(alpha: 0.05),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: LayoutBuilder(
                      builder: (context, c) => FertilizerProductImage(
                        images: f.images,
                        size: c.maxWidth,
                        borderRadius: 0,
                      ),
                    ),
                  ),
                ),
                if (offPct > 0)
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: const BoxDecoration(
                        color: _kAccent,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(14),
                          bottomRight: Radius.circular(12),
                        ),
                      ),
                      child: Text('$offPct% OFF',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                if (outOfStock)
                  Positioned.fill(
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text('Out_of_stock'.tr(),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                if (!outOfStock)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: quantity > 0
                        ? _QtyStepper(
                            quantity: quantity,
                            canAdd: quantity < f.availableQuantity,
                            onChange: onChangeQty,
                          )
                        : _AddButton(onTap: onAdd),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // NAME + QUANTITY  |  PRICE
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: f.productName,
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: '  ${f.unit}',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.black54),
                    ),
                  ]),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(height: 1.25),
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${f.sell.toStringAsFixed(0)}',
                    style: const TextStyle(
                        color: _kPrice,
                        fontSize: 15,
                        fontWeight: FontWeight.w800),
                  ),
                  if (saving > 0)
                    Text('₹${f.mrp.toStringAsFixed(0)}',
                        style: FertilizerTextStyles.mrpStrikethrough),
                ],
              ),
            ],
          ),
          // STORE
          if (f.storeName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  const Icon(Icons.storefront_outlined,
                      size: 13, color: Colors.black45),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      f.storeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, color: Colors.black54),
                    ),
                  ),
                ],
              ),
            ),
          if (!outOfStock && f.availableStock <= 20)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Only_X_left'
                    .tr(namedArgs: {'count': '${f.availableStock}'}),
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.orange[800]),
              ),
            ),
        ],
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  final VoidCallback onTap;
  const _AddButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 2,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _kAccent, width: 1.4),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 72,
          height: 34,
          child: Center(
            child: Text(
              'ADD'.tr(),
              style: const TextStyle(
                  color: _kAccent,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  letterSpacing: 0.5),
            ),
          ),
        ),
      ),
    );
  }
}

class _QtyStepper extends StatelessWidget {
  final int quantity;
  final bool canAdd;
  final ValueChanged<int> onChange;

  const _QtyStepper({
    required this.quantity,
    required this.canAdd,
    required this.onChange,
  });

  Widget _btn(IconData icon, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 28,
        height: 34,
        child: Icon(icon,
            size: 18, color: onTap == null ? Colors.white54 : Colors.white),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _kAccent,
      elevation: 2,
      borderRadius: BorderRadius.circular(10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _btn(Icons.remove, () => onChange(quantity - 1)),
          SizedBox(
            width: 22,
            child: Text('$quantity',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14)),
          ),
          _btn(Icons.add, canAdd ? () => onChange(quantity + 1) : null),
        ],
      ),
    );
  }
}
