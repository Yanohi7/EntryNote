import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

part 'wallpaper_art.dart';
part 'wallpaper_patterns.dart';

/// The same artwork is used on the canvas, in settings and in the purchase dialog.
class ThemeWallpaper extends StatelessWidget {
  const ThemeWallpaper({
    this.photoPath,
    this.x = 0,
    this.y = 0,
    this.zoom = 1,
    this.photoOpacity = 1,
    super.key,
    required this.style,
    this.preview = false,
    this.brightness,
  });
  final String style;
  final bool preview;
  final Brightness? brightness;

  final String? photoPath;
  final double x, y, zoom, photoOpacity;

  static const _solidColors = {
    'plain': (0xFFF0F1F4, 0xFF131519),
    'blue': (0xFFD8E8FF, 0xFF102843),
    'green': (0xFFD5F2E1, 0xFF0F3227),
    'purple': (0xFFEBDFFF, 0xFF332046),
    'slate': (0xFFDBE3E9, 0xFF202D37),
    'sage': (0xFFE5EDCD, 0xFF29311E),
    'linen': (0xFFF4E7D5, 0xFF33271F),
    'coral': (0xFFFFDCD2, 0xFF47232B),
    'teal': (0xFFCBF1F0, 0xFF073438),
    'indigo': (0xFFDDE0FF, 0xFF1F204A),
    'berry': (0xFFF8D9EC, 0xFF421932),
  };

  // The sky and the linework deliberately live on different layers.
  static const _scenes = {
    'notebook': (
      (0xFFFFFDF4, 0xFFF6F1DF, 0xFF5189C6),
      (0xFF192E48, 0xFF101E31, 0xFF79BDF5),
    ),
    'honey': (
      (0xFFFFF8D7, 0xFFFFD16F, 0xFFC1780C),
      (0xFF5A370C, 0xFF301D0B, 0xFFFFCC61),
    ),
    'bubbles': (
      (0xFF85D9FF, 0xFFEAD4FF, 0xFF4668E8),
      (0xFF062D63, 0xFF301454, 0xFF61DCFF),
    ),
    'stars': (
      (0xFFB6ACF4, 0xFFFFE3BD, 0xFF583391),
      (0xFF0C1033, 0xFF342463, 0xFFFFE296),
    ),
    'bows': (
      (0xFFFFF5ED, 0xFFFFC4D2, 0xFFB5134D),
      (0xFF451634, 0xFF200D1D, 0xFFFF8AAF),
    ),
    'ocean': (
      (0xFFB6F5F4, 0xFF3298CA, 0xFF0F5499),
      (0xFF063C61, 0xFF02152E, 0xFF42DCDD),
    ),
    'forest': (
      (0xFFD9F5E4, 0xFF7EBA94, 0xFF10583F),
      (0xFF174B42, 0xFF041C21, 0xFF50B68F),
    ),
    'geometry': (
      (0xFFFFEFCA, 0xFF86B8AC, 0xFF135856),
      (0xFF103E3D, 0xFF041820, 0xFFE8BF71),
    ),
    'dusk': (
      (0xFFD895F5, 0xFFFFD794, 0xFF8B3577),
      (0xFF30235A, 0xFFB33D64, 0xFFFF9785),
    ),
    'rose': (
      (0xFFFFF1E2, 0xFFF3BBC0, 0xFF9E1C43),
      (0xFF400C20, 0xFF160D19, 0xFFEE5474),
    ),
    'aurora': (
      (0xFFA0E4FF, 0xFFE8C6FF, 0xFF00A689),
      (0xFF061229, 0xFF14254C, 0xFF23FCDD),
    ),
    'eclipse': (
      (0xFFFFF0CD, 0xFFE7BB86, 0xFFB26710),
      (0xFF090B13, 0xFF20162A, 0xFFFFB633),
    ),
    'dunes': (
      (0xFFFFF0BB, 0xFFEC7C45, 0xFFA7401F),
      (0xFF472442, 0xFF923927, 0xFFFFAD5F),
    ),
    'alpine': (
      (0xFF98C9EF, 0xFFF5F9F2, 0xFF195C9A),
      (0xFF0C1B3E, 0xFF417997, 0xFF9BCFFF),
    ),
    'sakura': (
      (0xFFE9E0FF, 0xFFFFE4E7, 0xFFBE386D),
      (0xFF261A38, 0xFF51203F, 0xFFFFA0C5),
    ),
    'terrazzo': (
      (0xFFFFF4E3, 0xFFF6D2BB, 0xFFD05131),
      (0xFF303346, 0xFF211F2C, 0xFFFF845F),
    ),
    'blueprint': (
      (0xFFDDEFFF, 0xFF92BFF2, 0xFF124B9C),
      (0xFF09256B, 0xFF02316A, 0xFF99E6FF),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final path = photoPath;
    if (path == null || photoOpacity <= 0) return _compose(context);
    return PhotoWallpaper(
      path: path,
      x: x,
      y: y,
      zoom: zoom,
      opacity: photoOpacity,
      background: this,
    );
  }

  Widget _compose(BuildContext context, [Widget? photo]) {
    final dark =
        (brightness ?? Theme.of(context).brightness) == Brightness.dark;
    final mix = photo == null ? 0.0 : photoOpacity;
    if (photo != null && mix >= 1) return photo;
    final scene = _scenes[style];
    if (scene == null) {
      final pair = _solidColors[style] ?? _solidColors['plain']!;
      return ColoredBox(
        color: Color(dark ? pair.$2 : pair.$1),
        child: photo ?? const SizedBox.expand(),
      );
    }
    final (top, bottom, accent) = dark ? scene.$2 : scene.$1;
    final drawing = CustomPaint(
      painter: _ScenePainter(style, dark, preview, Color(accent)),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(top), Color(bottom)],
            ),
          ),
        ),
        ?photo,
        if (mix == 0)
          drawing
        else
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) {
              // Keep the subject clear and let the theme frame the photo.
              final remaining = 1 - mix;
              return RadialGradient(
                radius: 0.64,
                transform: const _FitPhotoMask(),
                colors: [
                  Colors.white.withValues(
                    alpha: remaining * remaining * remaining,
                  ),
                  Colors.white.withValues(alpha: remaining * remaining),
                  Colors.white.withValues(alpha: 1 - mix * mix * mix),
                ],
                stops: const [0, 0.36, 1],
              ).createShader(rect);
            },
            child: drawing,
          ),
      ],
    );
  }
}

// Fit the mask to the screen so the same portion of a portrait and a
// landscape photo stays clear, including the small editor preview.
class _FitPhotoMask extends GradientTransform {
  const _FitPhotoMask();

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final unit = bounds.shortestSide;
    if (unit == 0) return Matrix4.identity();
    return Matrix4.identity()
      ..translateByDouble(bounds.center.dx, bounds.center.dy, 0, 1)
      ..scaleByDouble(bounds.width / unit, bounds.height / unit, 1, 1)
      ..translateByDouble(-bounds.center.dx, -bounds.center.dy, 0, 1);
  }
}

class PhotoWallpaper extends StatefulWidget {
  const PhotoWallpaper({
    super.key,
    required this.path,
    this.x = 0,
    this.y = 0,
    this.zoom = 1,
    this.opacity = 1,
    this.background,
  });
  final String path;
  final double x, y, zoom;
  final double opacity;
  final ThemeWallpaper? background;

  static ImageProvider<Object> imageProvider(
    String path,
    BuildContext context,
  ) {
    final screen = MediaQuery.sizeOf(context);
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    // Leave room to zoom without decoding the original camera image at full size.
    final edge = ((screen.longestSide * pixelRatio * 1.4 / 256).ceil() * 256)
        .clamp(1536, 3840)
        .toInt();
    return ResizeImage(
      FileImage(File(path)),
      width: edge,
      height: edge,
      policy: ResizeImagePolicy.fit,
    );
  }

  static ({Size photo, Offset pan}) crop(
    Size viewport,
    Size source,
    double zoom,
  ) {
    final scale = math.max(
      viewport.width / source.width,
      viewport.height / source.height,
    );
    final photo = source * (scale * zoom);
    final overflowX = math.max(0.0, photo.width - viewport.width);
    final overflowY = math.max(0.0, photo.height - viewport.height);
    // At 100%, center the small crop caused by nearly matching aspect ratios.
    return (
      photo: photo,
      pan: Offset(
        zoom == 1 && overflowX <= viewport.width * 0.04 ? 0 : overflowX,
        zoom == 1 && overflowY <= viewport.height * 0.04 ? 0 : overflowY,
      ),
    );
  }

  @override
  State<PhotoWallpaper> createState() => _PhotoWallpaperState();
}

class _PhotoWallpaperState extends State<PhotoWallpaper> {
  ImageProvider<Object>? _provider;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _frame;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(PhotoWallpaper old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _resolve();
  }

  void _resolve() {
    final provider = PhotoWallpaper.imageProvider(widget.path, context);
    if (_provider == provider) return;
    _provider = provider;
    if (_listener != null) _stream?.removeListener(_listener!);
    _stream = provider.resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener(
      (info, _) {
        if (!mounted) {
          info.dispose();
          return;
        }
        final old = _frame;
        setState(() => _frame = info);
        old?.dispose();
      },
      onError: (Object _, StackTrace? _) {
        final old = _frame;
        if (mounted) setState(() => _frame = null);
        old?.dispose();
      },
    );
    _stream!.addListener(_listener!);
  }

  @override
  void dispose() {
    if (_listener != null) _stream?.removeListener(_listener!);
    _frame?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final image = _frame?.image;
      if (image == null) {
        return widget.background?._compose(context) ?? const SizedBox.expand();
      }
      final viewport = constraints.biggest;
      final (:photo, :pan) = PhotoWallpaper.crop(
        viewport,
        Size(image.width.toDouble(), image.height.toDouble()),
        widget.zoom,
      );
      final layer = ClipRect(
        child: Stack(
          children: [
            Positioned(
              left: (viewport.width - photo.width - pan.dx * widget.x) / 2,
              top: (viewport.height - photo.height - pan.dy * widget.y) / 2,
              width: photo.width,
              height: photo.height,
              child: RawImage(
                image: image,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.medium,
                opacity: AlwaysStoppedAnimation(widget.opacity),
              ),
            ),
          ],
        ),
      );
      return widget.background?._compose(context, layer) ?? layer;
    },
  );
}
