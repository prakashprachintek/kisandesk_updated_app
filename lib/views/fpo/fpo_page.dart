import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import './fpo_details_page.dart';

class _Fpo {
  final String title;
  final String address;
  final String district;
  final String image;
  final int memberCount;
  final String primaryCrop;
  final int establishedYear;

  const _Fpo({
    required this.title,
    required this.address,
    required this.district,
    required this.image,
    required this.memberCount,
    required this.primaryCrop,
    required this.establishedYear,
  });
}

// TODO: replace with real FPO data from the backend once an API exists.
const List<_Fpo> _dummyFpos = [
  _Fpo(
    title: "Nisarga FPC",
    address: "Munhalli, Tq, Main Road, Aland, Gulbarga-585302, Karnataka",
    district: "Gulbarga",
    image: "assets/nisarga.jpg",
    memberCount: 420,
    primaryCrop: "Toor Daal",
    establishedYear: 2018,
  ),
  _Fpo(
    title: "KisanDesk",
    address: "Nimbarga, Aland taluka, Gulbarga, Karnataka, India - 585213",
    district: "Gulbarga",
    image: "assets/Icon3.png",
    memberCount: 310,
    primaryCrop: "Sugarcane",
    establishedYear: 2020,
  ),
  _Fpo(
    title: "Kshemalingeashwara Agro PCL",
    address:
        "H NO. 3-85, VILLAGE NARONA TALUKA ALAND, Gulbarga, Karnataka, India - 585311",
    district: "Gulbarga",
    image: "assets/agro.webp",
    memberCount: 275,
    primaryCrop: "Cotton",
    establishedYear: 2016,
  ),
  _Fpo(
    title: "Bandalli FPC",
    address: "Gunj, Gulbarga, Karnataka, India",
    district: "Gulbarga",
    image: "assets/agro2.webp",
    memberCount: 190,
    primaryCrop: "Paddy",
    establishedYear: 2019,
  ),
  _Fpo(
    title: "BakkamPrabhu FPC",
    address: "Gunj, Gulbarga, Karnataka, India",
    district: "Gulbarga",
    image: "assets/agro3.webp",
    memberCount: 150,
    primaryCrop: "Toor Daal",
    establishedYear: 2021,
  ),
  _Fpo(
    title: "Shivashakti Farmer Producer Co.",
    address: "Belagavi Road, Belagavi, Karnataka, India",
    district: "Belagavi",
    image: "assets/pro.webp",
    memberCount: 505,
    primaryCrop: "Sugarcane",
    establishedYear: 2015,
  ),
  _Fpo(
    title: "Krishi Vikas FPC",
    address: "Hubli-Dharwad Road, Dharwad, Karnataka, India",
    district: "Dharwad",
    image: "assets/tata.webp",
    memberCount: 260,
    primaryCrop: "Cotton",
    establishedYear: 2017,
  ),
];

const Color _kBrandColor = Color(0xFF1B5E20);

class FPOPage extends StatefulWidget {
  const FPOPage({Key? key}) : super(key: key);

  @override
  State<FPOPage> createState() => _FPOPageState();
}

class _FPOPageState extends State<FPOPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedDistrict = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> get _districts =>
      ['All', ..._dummyFpos.map((f) => f.district).toSet().toList()..sort()];

  List<_Fpo> get _filteredFpos {
    return _dummyFpos.where((fpo) {
      final matchesDistrict =
          _selectedDistrict == 'All' || fpo.district == _selectedDistrict;
      final query = _searchQuery.trim().toLowerCase();
      final matchesSearch = query.isEmpty ||
          fpo.title.toLowerCase().contains(query) ||
          fpo.address.toLowerCase().contains(query) ||
          fpo.primaryCrop.toLowerCase().contains(query);
      return matchesDistrict && matchesSearch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredFpos;
    final totalMembers =
        _dummyFpos.fold<int>(0, (sum, f) => sum + f.memberCount);

    return Scaffold(
      appBar: AppBar(
        title: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search_FPOs'.tr(),
                hintStyle: const TextStyle(color: Colors.white70),
                prefixIcon: const Icon(Icons.search, color: Colors.white),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white.withOpacity(0.2),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // ---------- Dashboard summary ----------
          Container(
            width: double.infinity,
            color: _kBrandColor.withOpacity(0.06),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                _StatTile(
                  icon: Icons.groups_outlined,
                  label: 'FPOs'.tr(),
                  value: '${_dummyFpos.length}',
                ),
                const SizedBox(width: 12),
                _StatTile(
                  icon: Icons.people_alt_outlined,
                  label: 'Total_Members'.tr(),
                  value: '$totalMembers',
                ),
                const SizedBox(width: 12),
                _StatTile(
                  icon: Icons.location_on_outlined,
                  label: 'Districts'.tr(),
                  value: '${_districts.length - 1}',
                ),
              ],
            ),
          ),

          // ---------- District filter chips ----------
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: _districts.map((district) {
                  final selected = _selectedDistrict == district;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(district == 'All' ? 'All'.tr() : district),
                      selected: selected,
                      selectedColor: _kBrandColor,
                      backgroundColor: Colors.grey[200],
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) =>
                          setState(() => _selectedDistrict = district),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // ---------- List ----------
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No_FPOs_found'.tr(),
                      style: const TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final fpo = filtered[index];
                      return _FpoCard(
                        fpo: fpo,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => FPODetailsPage(
                              title: fpo.title,
                              image: fpo.image,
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
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _StatTile({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(icon, color: _kBrandColor, size: 20),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: Colors.grey[700]),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _FpoCard extends StatelessWidget {
  final _Fpo fpo;
  final VoidCallback onTap;

  const _FpoCard({required this.fpo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Colors.white, Color.fromARGB(215, 223, 241, 223)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 6,
              offset: const Offset(2, 3),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(14),
                bottomLeft: Radius.circular(14),
              ),
              child: Image.asset(
                fpo.image,
                width: 100,
                fit: BoxFit.cover,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fpo.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: _kBrandColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.location_on, size: 14, color: Colors.red),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            fpo.address,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Colors.black87),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _InfoBadge(icon: Icons.eco_outlined, label: fpo.primaryCrop),
                        _InfoBadge(
                            icon: Icons.people_outline,
                            label: 'X_members'
                                .tr(namedArgs: {'count': '${fpo.memberCount}'})),
                      ],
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

class _InfoBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _kBrandColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: _kBrandColor),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11, color: _kBrandColor, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
