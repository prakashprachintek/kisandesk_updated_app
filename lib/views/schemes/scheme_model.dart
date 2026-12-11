import 'package:flutter/material.dart';

enum SchemeDepartment {
  agriculture('Agriculture', Icons.grass, Color(0xFF1F7A3A)),
  horticulture('Horticulture', Icons.local_florist, Color(0xFFD9822B)),
  animalHusbandry('Animal husbandry', Icons.pets, Color(0xFF8D5A2B)),
  sericulture('Sericulture', Icons.spa, Color(0xFF7B5EA7)),
  fisheries('Fisheries', Icons.set_meal, Color(0xFF1C7EA8)),
  cooperation('Cooperation & credit', Icons.account_balance, Color(0xFFB4441C));

  final String label;
  final IconData icon;
  final Color color;
  const SchemeDepartment(this.label, this.icon, this.color);
}

class GovtScheme {
  final String name;
  final SchemeDepartment department;
  final String category;
  final String eligibility;
  final String benefit;
  final String applyAt;
  final String url;
  final String note;

  const GovtScheme({
    required this.name,
    required this.department,
    required this.category,
    required this.eligibility,
    required this.benefit,
    required this.applyAt,
    required this.url,
    this.note = '',
  });

  /// "raitamitra.karnataka.gov.in" from the full URL.
  String get host => url
      .replaceFirst(RegExp(r'^https?://(www\.)?'), '')
      .replaceFirst(RegExp(r'/.*$'), '');

  bool matches(String query) {
    if (query.isEmpty) return true;
    final haystack = [
      name,
      department.label,
      category,
      eligibility,
      benefit,
      applyAt,
      note,
    ].join(' ').toLowerCase();
    return haystack.contains(query);
  }
}
