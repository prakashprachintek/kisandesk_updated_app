import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'dart:ui' as ui show TextDirection;
import 'package:url_launcher/url_launcher.dart';

import 'scheme_model.dart';
import 'schemes_data.dart';

const Color _kGreen = Color(0xFF1D6C5C); // app brand green
const Color _kDeep = Color(0xFF0F4D25);
const Color _kSun = Color(0xFFF2B705);
const Color _kSoil = Color(0xFFB4441C);
const Color _kBg = Color(0xFFF7F9F2);
const Color _kLine = Color(0xFFDBE5D5);
const Color _kMute = Color(0xFF4D6152);

/// Karnataka government schemes for farmers: searchable, filterable by
/// department, each with who it's for, what you get, where to apply and a
/// link to the official department website.
class GovtSchemesPage extends StatefulWidget {
  const GovtSchemesPage({super.key});

  @override
  State<GovtSchemesPage> createState() => _GovtSchemesPageState();
}

class _GovtSchemesPageState extends State<GovtSchemesPage> {
  final _searchController = TextEditingController();
  SchemeDepartment? _department; // null = all
  String _query = '';

  List<GovtScheme> get _visible => kKarnatakaSchemes
      .where((s) => _department == null || s.department == _department)
      .where((s) => s.matches(_query))
      .toList();

  int _countFor(SchemeDepartment? d) => d == null
      ? kKarnatakaSchemes.length
      : kKarnatakaSchemes.where((s) => s.department == d).length;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could_not_open_link'.tr())),
      );
    }
  }

  void _reset() {
    _searchController.clear();
    setState(() {
      _query = '';
      _department = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final m = _FilterMetrics.of(context);
    return Scaffold(
      backgroundColor: _kBg,
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: CustomScrollView(
          slivers: [
            _buildHero(context),
            SliverPersistentHeader(
              pinned: true,
              delegate: _PinnedHeader(
                height: m.headerHeight,
                child: _buildFilters(m),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Text(
                  'X_of_Y_schemes'.tr(namedArgs: {
                    'shown': '${visible.length}',
                    'total': '${kKarnatakaSchemes.length}',
                  }),
                  style: const TextStyle(fontSize: 12.5, color: _kMute),
                ),
              ),
            ),
            if (visible.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmpty(),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                sliver: SliverList.separated(
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) => _SchemeCard(
                    scheme: visible[i],
                    onOpen: () => _open(visible[i].url),
                  ),
                ),
              ),
            SliverToBoxAdapter(child: _buildFooter()),
          ],
        ),
      ),
    );
  }

  // ─── Hero: green fields under a turmeric sun ────────────────────────

  Widget _buildHero(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      expandedHeight: 210,
      backgroundColor: _kDeep,
      foregroundColor: Colors.white,
      title: Text('Govt_Schemes'.tr(),
          style: const TextStyle(fontWeight: FontWeight.bold)),
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.parallax,
        background: Stack(
          fit: StackFit.expand,
          children: [
            const CustomPaint(painter: _FieldsPainter()),
            Positioned(
              left: 18,
              right: 110,
              bottom: 92,
              child: Text(
                'Schemes_hero_subtitle'.tr(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                  shadows: [Shadow(color: Colors.black38, blurRadius: 4)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Search + department chips (pinned) ─────────────────────────────

  Widget _buildFilters(_FilterMetrics m) {
    final departments = <SchemeDepartment?>[null, ...SchemeDepartment.values];
    return Container(
      decoration: const BoxDecoration(
        color: _kBg,
        border: Border(bottom: BorderSide(color: _kLine)),
      ),
      padding: const EdgeInsets.fromLTRB(14, _FilterMetrics.padTop, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: SizedBox(
              height: m.searchHeight,
              child: TextField(
                controller: _searchController,
                style: _FilterMetrics.searchStyle,
                textAlignVertical: TextAlignVertical.center,
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: 'Search_schemes_hint'.tr(),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: EdgeInsets.zero,
                  prefixIcon: const Icon(Icons.search, color: _kMute),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kLine, width: 1.5),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kGreen, width: 1.8),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: _FilterMetrics.gap),
          SizedBox(
            height: m.chipHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 14),
              itemCount: departments.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final d = departments[i];
                final selected = _department == d;
                final color = d?.color ?? _kGreen;
                return Material(
                  color: selected ? color : Colors.white,
                  shape: StadiumBorder(
                      side: BorderSide(color: selected ? color : _kLine)),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => setState(() => _department = d),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (d != null) ...[
                            Icon(d.icon,
                                size: 16,
                                color: selected ? Colors.white : color),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            '${d == null ? 'All'.tr() : d.label}  ${_countFor(d)}',
                            style: _FilterMetrics.chipStyle.copyWith(
                              color: selected ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.search_off, size: 48, color: _kMute),
          const SizedBox(height: 10),
          Text('No_scheme_matches'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: _kMute, fontSize: 15)),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _reset,
            style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
            child: Text('Show_all_schemes'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      color: _kDeep,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Schemes_disclaimer'.tr(),
                style: const TextStyle(
                    color: Color(0xFFD9ECD9), fontSize: 13, height: 1.45)),
            const SizedBox(height: 8),
            Text('Schemes_free_to_apply'.tr(),
                style: const TextStyle(
                    color: Color(0xFFFFD65C),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.45)),
          ],
        ),
      ),
    );
  }
}

// ─── Scheme card ──────────────────────────────────────────────────────

class _SchemeCard extends StatelessWidget {
  final GovtScheme scheme;
  final VoidCallback onOpen;

  const _SchemeCard({required this.scheme, required this.onOpen});

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13.5, color: _kMute, height: 1.35)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 14, height: 1.35, color: Color(0xFF14281A))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = scheme.department;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kLine),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: d.color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _Tag(
                          icon: d.icon,
                          text: d.label,
                          color: d.color,
                          filled: true,
                        ),
                        _Tag(text: scheme.category, color: _kMute),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      scheme.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                        color: Color(0xFF14281A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    _row('Scheme_For'.tr(), scheme.eligibility),
                    _row('Scheme_You_get'.tr(), scheme.benefit),
                    _row('Scheme_Apply_at'.tr(), scheme.applyAt),
                    if (scheme.note.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 10),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: _kSun.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline,
                                size: 16, color: Color(0xFF8A6A00)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(scheme.note,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF5A4A1A),
                                      height: 1.35)),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Material(
                      color: _kSoil,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        onTap: onOpen,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 11),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.public,
                                  size: 18, color: Colors.white),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text.rich(
                                  TextSpan(children: [
                                    TextSpan(
                                      text: '${'Official_website'.tr()}  ',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                    TextSpan(
                                      text: scheme.host,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w400,
                                          color: Color(0xE6FFFFFF)),
                                    ),
                                  ]),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 13.5),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.open_in_new,
                                  size: 16, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final IconData? icon;
  final String text;
  final Color color;
  final bool filled;

  const _Tag({
    this.icon,
    required this.text,
    required this.color,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? color.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        border: filled ? null : Border.all(color: _kLine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(text,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}

/// Heights for the pinned search + filter header, measured from the real
/// text in the current language and font size. A fixed height overflowed
/// in Kannada, whose glyphs need more line height than English.
class _FilterMetrics {
  static const double padTop = 10;
  static const double gap = 8;
  static const double padBottom = 10;
  static const TextStyle chipStyle =
      TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
  static const TextStyle searchStyle = TextStyle(fontSize: 15);

  final double searchHeight;
  final double chipHeight;
  const _FilterMetrics(this.searchHeight, this.chipHeight);

  double get headerHeight =>
      padTop + searchHeight + gap + chipHeight + padBottom + 1; // + border

  static double _lineHeight(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        // Sample from the current language plus tall Latin glyphs.
        text: '${'Govt_Schemes'.tr()} ${'Search_schemes_hint'.tr()} Agy',
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: ui.TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final h = painter.height;
    painter.dispose();
    return h;
  }

  factory _FilterMetrics.of(BuildContext context) {
    final search = _lineHeight(context, searchStyle) + 26;
    final chip = _lineHeight(context, chipStyle) + 16;
    return _FilterMetrics(
      search < 46 ? 46 : search,
      chip < 36 ? 36 : chip,
    );
  }
}

class _PinnedHeader extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;
  _PinnedHeader({required this.height, required this.child});

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(
          BuildContext context, double shrinkOffset, bool overlapsContent) =>
      SizedBox.expand(child: child);

  @override
  bool shouldRebuild(_PinnedHeader old) => true;
}

/// Terraced green fields under a turmeric sun, with a farmhouse and trees.
class _FieldsPainter extends CustomPainter {
  const _FieldsPainter();

  Path _hill(Size s, double y0, double y1, double y2, double y3) {
    final w = s.width, h = s.height;
    return Path()
      ..moveTo(0, h * y0)
      ..cubicTo(w * .2, h * y1, w * .45, h * y2, w * .62, h * (y1 + y2) / 2)
      ..cubicTo(w * .8, h * y1, w * .9, h * y3, w, h * y3)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
  }

  void _striped(Canvas c, Path p, Color a, Color b, double gap, double angle) {
    c.save();
    c.clipPath(p);
    c.drawPath(p, Paint()..color = a);
    final paint = Paint()
      ..color = b
      ..strokeWidth = gap * 0.42;
    final bounds = p.getBounds();
    c.translate(bounds.center.dx, bounds.center.dy);
    c.rotate(angle);
    final r = bounds.longestSide;
    for (double x = -r; x < r; x += gap) {
      c.drawLine(Offset(x, -r), Offset(x, r), paint);
    }
    c.restore();
  }

  void _tree(Canvas c, Offset at, double scale) {
    c.drawRect(
        Rect.fromCenter(
            center: at.translate(0, 8 * scale),
            width: 5 * scale,
            height: 18 * scale),
        Paint()..color = const Color(0xFF3B2A1A));
    c.drawCircle(at.translate(0, -6 * scale), 15 * scale,
        Paint()..color = const Color(0xFF145C2C));
    c.drawCircle(at.translate(-7 * scale, -11 * scale), 8 * scale,
        Paint()..color = const Color(0xFF1D7438));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;

    // Sky
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1B6B3C), Color(0xFF3F9B57)],
        ).createShader(rect),
    );

    // Sun with glow
    final sun = Offset(w * 0.84, h * 0.42);
    canvas.drawCircle(
        sun, h * 0.24, Paint()..color = _kSun.withValues(alpha: 0.18));
    canvas.drawCircle(sun, h * 0.16, Paint()..color = _kSun);

    // Far hill
    canvas.drawPath(_hill(size, .66, .58, .64, .60),
        Paint()..color = const Color(0x8C5AA35A));

    // Striped crop fields, back to front
    _striped(canvas, _hill(size, .74, .66, .73, .70),
        const Color(0xFFC9D64F), const Color(0xFFB5C43F), 16, -0.1);
    _striped(canvas, _hill(size, .83, .76, .82, .79),
        const Color(0xFF9CC84A), const Color(0xFF86B53C), 12, 0.21);
    _striped(canvas, _hill(size, .92, .86, .91, .88),
        const Color(0xFF2F8F47), const Color(0xFF277D3D), 15, -0.31);

    // Farmhouse
    final house = Offset(w * 0.68, h * 0.74);
    canvas.drawRect(
        Rect.fromCenter(center: house, width: 34, height: 18),
        Paint()..color = const Color(0xFFF4EAD6));
    canvas.drawPath(
        Path()
          ..moveTo(house.dx - 21, house.dy - 9)
          ..lineTo(house.dx, house.dy - 24)
          ..lineTo(house.dx + 21, house.dy - 9)
          ..close(),
        Paint()..color = _kSoil);
    canvas.drawRect(
        Rect.fromCenter(
            center: house.translate(0, 3), width: 7, height: 12),
        Paint()..color = const Color(0xFF6B3A1F));

    // Trees
    _tree(canvas, Offset(w * 0.58, h * 0.70), 0.9);
    _tree(canvas, Offset(w * 0.61, h * 0.72), 0.7);
    _tree(canvas, Offset(w * 0.93, h * 0.66), 0.8);
    _tree(canvas, Offset(w * 0.08, h * 0.76), 0.85);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
