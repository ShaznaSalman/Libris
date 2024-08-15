import 'package:flutter/material.dart';

import '../data/taxonomy_rules.dart';

/// Icon and colour for each genre, theme and era.
class FacetStyle {
  const FacetStyle(this.icon, this.color);
  final IconData icon;
  final Color color;

  /// Two-stop gradient for tiles and generated covers.
  List<Color> gradient(Brightness b) {
    final hsl = HSLColor.fromColor(color);
    final light = hsl
        .withLightness((hsl.lightness + 0.12).clamp(0, 0.85))
        .toColor();
    final dark = hsl
        .withLightness((hsl.lightness - 0.18).clamp(0.08, 1))
        .toColor();
    return b == Brightness.dark ? [color, dark] : [light, color];
  }
}

const _genre = <String, FacetStyle>{
  'classics': FacetStyle(Icons.workspace_premium, Color(0xFFB8860B)),
  'novels': FacetStyle(Icons.menu_book, Color(0xFF6D4C41)),
  'mystery': FacetStyle(Icons.search, Color(0xFF37474F)),
  'scifi': FacetStyle(Icons.rocket_launch, Color(0xFF1565C0)),
  'fantasy': FacetStyle(Icons.auto_awesome, Color(0xFF7B1FA2)),
  'horror': FacetStyle(Icons.nightlight, Color(0xFF8B1A1A)),
  'romance': FacetStyle(Icons.favorite, Color(0xFFD81B60)),
  'adventure': FacetStyle(Icons.explore, Color(0xFFEF6C00)),
  'historical': FacetStyle(Icons.account_balance, Color(0xFF795548)),
  'western': FacetStyle(Icons.landscape, Color(0xFFBF6A2B)),
  'war': FacetStyle(Icons.shield, Color(0xFF556B2F)),
  'humour': FacetStyle(Icons.sentiment_very_satisfied, Color(0xFFF9A825)),
  'folklore': FacetStyle(Icons.castle, Color(0xFF00897B)),
  'poetry': FacetStyle(Icons.edit_note, Color(0xFFAD1457)),
  'drama': FacetStyle(Icons.theater_comedy, Color(0xFF6A1B9A)),
  'short': FacetStyle(Icons.short_text, Color(0xFF0277BD)),
  'children': FacetStyle(Icons.child_care, Color(0xFF43A047)),
  'biography': FacetStyle(Icons.person, Color(0xFF5D4037)),
  'history': FacetStyle(Icons.history_edu, Color(0xFF8D6E63)),
  'philosophy': FacetStyle(Icons.psychology, Color(0xFF455A64)),
  'religion': FacetStyle(Icons.self_improvement, Color(0xFF5E35B1)),
  'science': FacetStyle(Icons.science, Color(0xFF00838F)),
  'travel': FacetStyle(Icons.travel_explore, Color(0xFF0097A7)),
  'essays': FacetStyle(Icons.article, Color(0xFF546E7A)),
  'society': FacetStyle(Icons.groups, Color(0xFF3949AB)),
  'arts': FacetStyle(Icons.palette, Color(0xFFE64A19)),
  'cooking': FacetStyle(Icons.restaurant, Color(0xFF8D9C2B)),
};

const _theme = <String, FacetStyle>{
  'love': FacetStyle(Icons.favorite_border, Color(0xFFE91E63)),
  'family': FacetStyle(Icons.family_restroom, Color(0xFF8D6E63)),
  'coming_of_age': FacetStyle(Icons.trending_up, Color(0xFF26A69A)),
  'friendship': FacetStyle(Icons.handshake, Color(0xFFFFA000)),
  'sea': FacetStyle(Icons.sailing, Color(0xFF0277BD)),
  'crime': FacetStyle(Icons.gavel, Color(0xFF455A64)),
  'supernatural': FacetStyle(Icons.blur_on, Color(0xFF6A1B9A)),
  'class': FacetStyle(Icons.diamond, Color(0xFF9E7C0C)),
  'power': FacetStyle(Icons.flag, Color(0xFFC62828)),
  'utopia': FacetStyle(Icons.location_city, Color(0xFF00695C)),
  'survival': FacetStyle(Icons.local_fire_department, Color(0xFFE65100)),
  'nature': FacetStyle(Icons.forest, Color(0xFF2E7D32)),
  'faith': FacetStyle(Icons.brightness_7, Color(0xFF7E57C2)),
  'women': FacetStyle(Icons.woman, Color(0xFFC2185B)),
  'exploration': FacetStyle(Icons.map, Color(0xFF00838F)),
  'mind': FacetStyle(Icons.bubble_chart, Color(0xFF512DA8)),
  'freedom': FacetStyle(Icons.link_off, Color(0xFF6D4C41)),
  'war_cost': FacetStyle(Icons.military_tech, Color(0xFF616161)),
  'holidays': FacetStyle(Icons.celebration, Color(0xFFD32F2F)),
};

const _era = <String, FacetStyle>{
  'ancient': FacetStyle(Icons.temple_buddhist, Color(0xFFB07A3B)),
  'medieval': FacetStyle(Icons.fort, Color(0xFF6D4C41)),
  'renaissance': FacetStyle(Icons.brush, Color(0xFF8E24AA)),
  'c18': FacetStyle(Icons.local_library, Color(0xFF5C6BC0)),
  'c19': FacetStyle(Icons.train, Color(0xFF00796B)),
  'c20': FacetStyle(Icons.radio, Color(0xFFEF6C00)),
};

const _fallback = FacetStyle(Icons.bookmark, Color(0xFF607D8B));

FacetStyle styleFor(String kind, String id) =>
    switch (kind) {
      'genre' => _genre[id],
      'theme' => _theme[id],
      'era' => _era[id],
      _ => null,
    } ??
    _fallback;

/// Style for a book's generated cover: from its first genre, else a hash.
FacetStyle coverStyleFor(List<String> genreIds, int bookId) {
  for (final g in genreIds) {
    if (g == 'classics' || g == 'novels') continue; // too generic
    final s = _genre[g];
    if (s != null) return s;
  }
  final all = _genre.values.toList();
  return all[bookId.abs() % all.length];
}

/// Display label for "genre:mystery" etc.
String facetLabel(String kind, String id) => facetById(kind, id)?.label ?? id;
