import 'dart:async';

import 'package:flutter/material.dart';

import 'fpo_agro_partner_home_page.dart';

/// A text field that searches a backend endpoint as the user types
/// (debounced) and shows matching results in a dropdown list beneath it.
/// Generic over the result type `T` so it can back both the product
/// picker and (via [SearchableFarmerField]) the farmer picker.
class SearchableDropdownField<T> extends StatefulWidget {
  final String label;
  final Future<List<T>> Function(String query) search;
  final String Function(T) displayText;
  final String? Function(T)? subtitleText;
  final void Function(T) onSelected;
  final TextEditingController controller;
  final String? Function(String?)? validator;

  /// Called whenever the text changes (including edits made after a
  /// selection) — lets the caller invalidate a previously selected item, so
  /// e.g. editing "Ravi (9590865999)" into something else doesn't leave a
  /// stale selection silently backing the form.
  final VoidCallback? onQueryChanged;

  /// Extra rows appended below the search results — e.g. an "add as new
  /// farmer" option when nothing matches. Rebuilt on every keystroke so it
  /// can react to the current query text; call the provided `close`
  /// callback from a row's onTap to collapse the dropdown afterward.
  final List<Widget> Function(
      String query, bool hasResults, VoidCallback close)? extraOptionsBuilder;

  const SearchableDropdownField({
    super.key,
    required this.label,
    required this.search,
    required this.displayText,
    required this.onSelected,
    required this.controller,
    this.subtitleText,
    this.validator,
    this.extraOptionsBuilder,
    this.onQueryChanged,
  });

  @override
  State<SearchableDropdownField<T>> createState() =>
      _SearchableDropdownFieldState<T>();
}

class _SearchableDropdownFieldState<T>
    extends State<SearchableDropdownField<T>> {
  final _focusNode = FocusNode();
  Timer? _debounce;
  List<T> _results = [];
  bool _isSearching = false;
  bool _showResults = false;

  @override
  void initState() {
    super.initState();
    // Regaining focus on a field that already shows a picked value (e.g.
    // "Ravi (9590865999)") selects all of it, so the next keystroke
    // replaces it cleanly instead of inserting into the middle and
    // producing a garbled query like "Prak9590865100)".
    _focusNode.addListener(() {
      if (_focusNode.hasFocus && widget.controller.text.isNotEmpty) {
        widget.controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.controller.text.length,
        );
      }
    });
  }

  void _onChanged(String query) {
    // TextFormField's controller already reflects `query` by the time
    // onChanged fires — reassigning controller.value here was redundant
    // and, worse, could reset the cursor position on every keystroke
    // (the new TextEditingValue's selection doesn't reliably track the
    // just-typed text), corrupting fast typing into the field.
    widget.onQueryChanged?.call();
    _debounce?.cancel();
    setState(() => _showResults = query.trim().isNotEmpty);
    if (query.trim().length < 2) {
      setState(() => _results = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      setState(() => _isSearching = true);
      try {
        final results = await widget.search(query.trim());
        if (!mounted) return;
        setState(() {
          _results = results;
          _isSearching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _results = [];
          _isSearching = false;
        });
      }
    });
  }

  void _select(T item) {
    widget.controller.text = widget.displayText(item);
    widget.onSelected(item);
    setState(() {
      _showResults = false;
      _results = [];
    });
    FocusScope.of(context).unfocus();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.controller.text;
    final extras = widget.extraOptionsBuilder?.call(
          query,
          _results.isNotEmpty,
          () => setState(() {
            _showResults = false;
            _results = [];
          }),
        ) ??
        const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.controller,
          focusNode: _focusNode,
          onChanged: _onChanged,
          onTap: () {
            if (widget.controller.text.trim().isNotEmpty) {
              setState(() => _showResults = true);
            }
          },
          validator: widget.validator,
          decoration: InputDecoration(
            labelText: widget.label,
            suffixIcon: _isSearching
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : const Icon(Icons.search),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey.shade400),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: kFpoBrandColor, width: 2),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
        ),
        if (_showResults && (_results.isNotEmpty || extras.isNotEmpty))
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.shade300),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (final item in _results)
                  ListTile(
                    dense: true,
                    title: Text(widget.displayText(item)),
                    subtitle: widget.subtitleText == null
                        ? null
                        : (widget.subtitleText!(item) == null
                            ? null
                            : Text(widget.subtitleText!(item)!)),
                    onTap: () => _select(item),
                  ),
                ...extras,
              ],
            ),
          ),
      ],
    );
  }
}
