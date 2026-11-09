import 'dart:async';
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_config.dart';
import '../services/user_session.dart';
import 'fpo_agro_partner_home_page.dart';
import 'partner_common.dart';

const int _kPageSize = 10;

String _text(Object? value) => (value ?? '').toString().trim();

String _wholeNumber(Object? value) => parseAmount(value).toStringAsFixed(0);

String _firstImageUrl(Map<String, dynamic> json) {
  final images = json['images'] as List<dynamic>?;
  if (images == null || images.isEmpty) return '';
  final first = images.first;
  return first is Map ? _text(first['url']) : '';
}

/// What a product list shows for one row of an API response.
class _ProductRow {
  final String name;
  final String subtitle;
  final String imageUrl;
  final String status;

  /// Label and value pairs shown under the name.
  final List<MapEntry<String, String>> facts;

  const _ProductRow({
    required this.name,
    required this.subtitle,
    required this.imageUrl,
    required this.status,
    required this.facts,
  });
}

/// Products from Kisandesk's catalog (`kisandesk_catalog/fetch_products`).
class DealerCatalogPage extends StatelessWidget {
  const DealerCatalogPage({super.key});

  static _ProductRow _toRow(Map<String, dynamic> json) {
    final size = '${_text(json['size'])} ${_text(json['unit'])}'.trim();
    return _ProductRow(
      name: _text(json['product_name']),
      subtitle: [_text(json['company_name']), _text(json['category'])]
          .where((part) => part.isNotEmpty)
          .join(' • '),
      imageUrl: _firstImageUrl(json),
      status: _text(json['status']),
      facts: [
        MapEntry(tr('Pack_Size'), size),
        MapEntry(tr('Pieces_per_box'), _wholeNumber(json['pieces_per_box'])),
        if (_text(json['content']).isNotEmpty)
          MapEntry(tr('Content'), _text(json['content'])),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return _ProductListPage(
      title: tr('Product_Catalog'),
      endpoint: 'kisandesk_catalog/fetch_products',
      extraBody: {"userType": UserSession.partnerUserType ?? ""},
      toRow: _toRow,
    );
  }
}

/// The Dealer's stock (`dealer_inventory/fetch_inventory`). Quantities are
/// shown as the server computes them, not re-derived from total and sold.
class DealerInventoryPage extends StatelessWidget {
  const DealerInventoryPage({super.key});

  static _ProductRow _toRow(Map<String, dynamic> json) {
    final pack =
        '${_text(json['product_quantity'])} ${_text(json['product_unit'])}'
            .trim();
    return _ProductRow(
      name: _text(json['product_name']),
      subtitle: [_text(json['product_category']), pack]
          .where((part) => part.isNotEmpty)
          .join(' • '),
      imageUrl: _firstImageUrl(json),
      status: _text(json['status']),
      facts: [
        MapEntry(tr('Sale_Price'), formatRupees(parseAmount(json['sale_price']))),
        MapEntry(tr('Available'), _wholeNumber(json['available_quantity'])),
        MapEntry(tr('Total_Stock'), _wholeNumber(json['total_quantity'])),
        MapEntry(tr('Sold'), _wholeNumber(json['sold_quantity'])),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return _ProductListPage(
      title: tr('Inventory_Dashboard'),
      endpoint: 'dealer_inventory/fetch_inventory',
      extraBody: const {},
      toRow: _toRow,
    );
  }
}

/// Searchable, load-more product list shared by the catalog and inventory.
class _ProductListPage extends StatefulWidget {
  final String title;
  final String endpoint;
  final Map<String, dynamic> extraBody;
  final _ProductRow Function(Map<String, dynamic> json) toRow;

  const _ProductListPage({
    required this.title,
    required this.endpoint,
    required this.extraBody,
    required this.toRow,
  });

  @override
  State<_ProductListPage> createState() => _ProductListPageState();
}

class _ProductListPageState extends State<_ProductListPage> {
  // keepScrollOffset off: a new search rebuilds the list, which should start
  // at the top rather than restore the previous list's position.
  final _scrollController = ScrollController(keepScrollOffset: false);
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<_ProductRow> _rows = [];
  String _searchQuery = '';
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  int _nextPage = 1;
  int _total = 0;

  /// Bumped on every reset. A response from an older request is ignored, so
  /// typing quickly can't show results for an earlier search.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _fetch(reset: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_isLoading || _isLoadingMore || _rows.length >= _total) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _fetch();
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      _searchQuery = value.trim();
      _fetch(reset: true);
    });
  }

  Future<void> _fetch({bool reset = false}) async {
    if (reset) _requestId++;
    final requestId = _requestId;

    setState(() {
      if (reset) {
        _isLoading = true;
        _error = null;
      } else {
        _isLoadingMore = true;
      }
    });

    final userId = UserSession.partnerAdminUserId ?? "";
    if (userId.isEmpty) {
      setState(() {
        _error = tr('Store_info_missing_switch_again');
        _isLoading = false;
        _isLoadingMore = false;
      });
      return;
    }

    final page = reset ? 1 : _nextPage;
    try {
      final response = await http.post(
        Uri.parse("${KD.api}/${widget.endpoint}"),
        headers: KD.headers,
        body: jsonEncode({
          "userId": userId,
          "search": _searchQuery,
          "currentPage": page,
          "pageSize": _kPageSize,
          "status": "",
          "category": "",
          ...widget.extraBody,
        }),
      );
      final body = jsonDecode(response.body);
      if (!mounted || requestId != _requestId) return;

      if (response.statusCode == 200 && body["status"] == "success") {
        final rows = (body["results"] as List<dynamic>? ?? [])
            .map((e) => widget.toRow(e as Map<String, dynamic>))
            .toList();
        // A fast response can arrive before the loading spinner has replaced
        // the old list, so that list's position has to be reset explicitly.
        if (reset && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
        setState(() {
          _rows = reset ? rows : [..._rows, ...rows];
          _total = (body["total"] as num?)?.toInt() ?? _rows.length;
          _nextPage = page + 1;
          _isLoading = false;
          _isLoadingMore = false;
        });
      } else {
        setState(() {
          _error = body["message"]?.toString() ?? tr('Failed_to_load_products');
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = tr('Please_check_your_internet_connection');
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: tr('Search_products'),
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return PartnerErrorView(
        message: _error!,
        onRetry: () => _fetch(reset: true),
      );
    }
    if (_rows.isEmpty) {
      return Center(
        child: Text(
          tr('No_products_found'),
          style: TextStyle(color: Colors.grey[600]),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _fetch(reset: true),
      child: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        children: [
          ..._rows.map(_buildRow),
          if (_isLoadingMore)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Widget _buildRow(_ProductRow row) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildImage(row.imageUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        row.name.isEmpty ? '-' : row.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    if (row.status.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        row.status,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: row.status.toLowerCase() == 'active'
                              ? Colors.green[700]
                              : Colors.grey[600],
                        ),
                      ),
                    ],
                  ],
                ),
                if (row.subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 4),
                    child: Text(
                      row.subtitle,
                      style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                    ),
                  ),
                for (final fact in row.facts)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            fact.key,
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey[700]),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            fact.value.isEmpty ? '-' : fact.value,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImage(String url) {
    const size = 64.0;
    final placeholder = Container(
      width: size,
      height: size,
      color: const Color(0xFFE8F5E9),
      child: const Icon(Icons.inventory_2_outlined, color: kFpoBrandColor),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: url.isEmpty
          ? placeholder
          : Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => placeholder,
            ),
    );
  }
}
