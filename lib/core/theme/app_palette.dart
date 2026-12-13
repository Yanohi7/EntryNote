// Curated palettes provide coordinated colors in both brightness modes.

import 'package:flutter/material.dart';

class AppPalette {
  const AppPalette(
    this.id,
    this.name,
    this.primary,
    this.secondary,
    this.darkPrimary,
    this.darkSecondary, {
    this.isPremium = true,
  });

  final bool isPremium;
  final String id;
  final String name;
  final Color primary;
  final Color secondary;
  final Color darkPrimary;
  final Color darkSecondary;

  String get backgroundStyle => id == 'graphite' ? 'plain' : id;

  static const graphite = AppPalette(
    'graphite',
    'Graphite',
    Color(0xFF343E4B),
    Color(0xFF596779),
    Color(0xFFBCC9DA),
    Color(0xFFA5B5CB),
    isPremium: false,
  );

  static const presets = [
    graphite,
    AppPalette(
      'blue',
      'Blue',
      Color(0xFF3574D4),
      Color(0xFF526C98),
      Color(0xFFAFC8F2),
      Color(0xFF91ADDB),
      isPremium: false,
    ),
    AppPalette(
      'green',
      'Green',
      Color(0xFF21975D),
      Color(0xFF4D806C),
      Color(0xFF78EBAB),
      Color(0xFF99BEAF),
      isPremium: false,
    ),
    AppPalette(
      'purple',
      'Purple',
      Color(0xFF9454C0),
      Color(0xFF836799),
      Color(0xFFD2B7E7),
      Color(0xFFB6A7DC),
      isPremium: false,
    ),
    AppPalette(
      'slate',
      'Slate',
      Color(0xFF465D71),
      Color(0xFF647B8D),
      Color(0xFFAFC7DF),
      Color(0xFF96B6C4),
      isPremium: false,
    ),
    AppPalette(
      'sage',
      'Sage',
      Color(0xFF637326),
      Color(0xFF77704C),
      Color(0xFFCDD985),
      Color(0xFFD0C69A),
      isPremium: false,
    ),
    AppPalette(
      'linen',
      'Linen',
      Color(0xFF795A43),
      Color(0xFF8A6B5A),
      Color(0xFFE6BE9B),
      Color(0xFFD5B4A2),
      isPremium: false,
    ),
    AppPalette(
      'coral',
      'Coral',
      Color(0xFFB5463D),
      Color(0xFF965338),
      Color(0xFFFFAA98),
      Color(0xFFF5BA80),
      isPremium: false,
    ),
    AppPalette(
      'teal',
      'Teal',
      Color(0xFF007873),
      Color(0xFF27687A),
      Color(0xFF6BDCD1),
      Color(0xFF8BCFDD),
      isPremium: false,
    ),
    AppPalette(
      'indigo',
      'Indigo',
      Color(0xFF4149A1),
      Color(0xFF58639B),
      Color(0xFFB3BEFF),
      Color(0xFFA4C9F2),
      isPremium: false,
    ),
    AppPalette(
      'berry',
      'Berry',
      Color(0xFF883463),
      Color(0xFF854F7B),
      Color(0xFFF4A4D4),
      Color(0xFFCEACED),
      isPremium: false,
    ),

    AppPalette(
      'honey',
      'Honey',
      Color(0xFF995C06),
      Color(0xFF926D27),
      Color(0xFFFFD178),
      Color(0xFFE7B882),
    ),
    AppPalette(
      'notebook',
      'Notebook',
      Color(0xFF204582),
      Color(0xFFAD4155),
      Color(0xFF9FD7FF),
      Color(0xFFFF9EAE),
    ),
    AppPalette(
      'bubbles',
      'Bubbles',
      Color(0xFF1263A5),
      Color(0xFF7840B5),
      Color(0xFF78E7FF),
      Color(0xFFF2BBFE),
    ),
    AppPalette(
      'stars',
      'Stars',
      Color(0xFF5533A2),
      Color(0xFF96561F),
      Color(0xFFFFD983),
      Color(0xFFB9A7FF),
    ),
    AppPalette(
      'bows',
      'Bows',
      Color(0xFFA02153),
      Color(0xFFAE4B51),
      Color(0xFFFF95B3),
      Color(0xFFFFD6B8),
    ),
    AppPalette(
      'ocean',
      'Ocean',
      Color(0xFF066398),
      Color(0xFF536BAD),
      Color(0xFF54E1FF),
      Color(0xFFA7B8EF),
    ),
    AppPalette(
      'forest',
      'Forest',
      Color(0xFF14634D),
      Color(0xFF926936),
      Color(0xFF83DC97),
      Color(0xFFE0BC82),
    ),
    AppPalette(
      'geometry',
      'Geometry',
      Color(0xFF116760),
      Color(0xFF8C7196),
      Color(0xFFF0CA86),
      Color(0xFFD5B8DF),
    ),
    AppPalette(
      'dusk',
      'Dusk',
      Color(0xFFA33E7F),
      Color(0xFF456F92),
      Color(0xFFFFA387),
      Color(0xFF96C4E7),
    ),
    AppPalette(
      'rose',
      'Rose',
      Color(0xFFAE163D),
      Color(0xFF81674A),
      Color(0xFFFF7793),
      Color(0xFFD8BE9C),
    ),
    AppPalette(
      'aurora',
      'Aurora',
      Color(0xFF006E69),
      Color(0xFF6D49A3),
      Color(0xFF62EAC9),
      Color(0xFFC1AAFF),
    ),
    AppPalette(
      'eclipse',
      'Eclipse',
      Color(0xFF7C4B1D),
      Color(0xFF73536B),
      Color(0xFFFFD49D),
      Color(0xFFDFA6A0),
    ),
    AppPalette(
      'dunes',
      'Dunes',
      Color(0xFFA34022),
      Color(0xFFAD7629),
      Color(0xFFFFAC80),
      Color(0xFFF4CB8F),
    ),
    AppPalette(
      'alpine',
      'Alpine',
      Color(0xFF265A7C),
      Color(0xFF43776D),
      Color(0xFF96D9F7),
      Color(0xFF92D8C9),
    ),
    AppPalette(
      'sakura',
      'Sakura',
      Color(0xFFA03862),
      Color(0xFF67548F),
      Color(0xFFFFA9C7),
      Color(0xFFD6B9FA),
    ),
    AppPalette(
      'terrazzo',
      'Terrazzo',
      Color(0xFF9D422F),
      Color(0xFF34726C),
      Color(0xFFFFAE94),
      Color(0xFF87D7C4),
    ),
    AppPalette(
      'blueprint',
      'Blueprint',
      Color(0xFF154BA0),
      Color(0xFF017793),
      Color(0xFF94C8FF),
      Color(0xFF62DDE4),
    ),
  ];
}
