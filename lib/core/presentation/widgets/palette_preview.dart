import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import 'wallpaper.dart';

/// Render swatches without constructing a full ThemeData for every preset.
class PalettePreview extends StatelessWidget {
  const PalettePreview({
    super.key,
    required this.palette,
    this.height = 48,
    this.brightness,
  });
  final AppPalette palette;
  final double height;
  final Brightness? brightness;

  @override
  Widget build(BuildContext context) {
    final mode = brightness ?? Theme.of(context).brightness;
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: ThemeWallpaper(
            style: palette.backgroundStyle,
            brightness: mode,
            preview: true,
          ),
        ),
      ),
    );
  }
}
