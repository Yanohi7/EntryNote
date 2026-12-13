part of 'wallpaper.dart';

class _ScenePainter extends CustomPainter {
  const _ScenePainter(this.style, this.dark, this.preview, this.accent);
  final String style;
  final bool dark;
  final bool preview;
  final Color accent;

  Paint _fill(Color color, double opacity) =>
      Paint()..color = color.withValues(alpha: opacity * (preview ? 1 : 0.84));

  Paint _line(double opacity, double width) => _fill(accent, opacity)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // Use the short side as the unit so circles and petals keep their shape.
    final scale = size.shortestSide / 100;
    final w = size.width / scale;
    final h = size.height / scale;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(scale);
    switch (style) {
      case 'bubbles':
        _bubbles(canvas, w, h);
      case 'stars':
        _constellations(canvas, w, h);
      case 'bows':
        _bows(canvas, w, h);
      case 'aurora':
        _stars(canvas, w, h);
        _ribbons(canvas, w, h);
      case 'eclipse':
        _stars(canvas, w, h);
        _eclipse(canvas, w, h);
      case 'dunes':
        _dunes(canvas, w, h);
      case 'dusk':
        _city(canvas, w, h);
      case 'alpine':
      case 'forest':
        _landscape(canvas, w, h);
      case 'ocean':
        _ocean(canvas, w, h);
      case 'blueprint':
        _blueprint(canvas, w, h);
      case 'sakura':
      case 'rose':
        _petals(canvas, w, h);
      case 'geometry':
        _deco(canvas, w, h);
      case 'terrazzo':
        _terrazzo(canvas, w, h);
      case 'notebook':
        _notebook(canvas, w, h);
      case 'honey':
        _honeycomb(canvas, w, h);
    }
    canvas.restore();
  }

  void _city(Canvas c, double w, double h) {
    _stars(c, w, h);
    final center = Offset(w * .65, h * .3);
    const sun = Color(0xFFFFCB7B);
    c.drawCircle(center, 18, _fill(sun, 1));
    final random = math.Random(20);
    for (var row = 0; row < 3; row++) {
      final color = dark ? const Color(0xFF1A113D) : const Color(0xFF622964);
      final y = h * (.49 + row * .17);
      for (double x = 0; x < w;) {
        final width = 4 + random.nextDouble() * 9;
        final top = y - random.nextDouble() * h * .16;
        final ink = _fill(color, .43 + row * .19);
        c.drawRect(Rect.fromLTWH(x, top, width + .1, h - top), ink);
        if (width > 10) {
          c.drawRect(
            Rect.fromLTWH(x + width * .24, top - 3, width * .52, 3),
            ink,
          );
          c.drawLine(
            Offset(x + width * .5, top - 3),
            Offset(x + width * .5, top - 10),
            ink..strokeWidth = .55,
          );
        }
        for (double wx = x + 1; wx < x + width - 1.5; wx += 2.8) {
          for (double wy = top + 2; wy < math.min(h, top + 26); wy += 4) {
            if (random.nextDouble() < .35) {
              c.drawRect(Rect.fromLTWH(wx, wy, 1.4, 1.9), _fill(sun, .8));
            }
          }
        }
        x += width;
      }
    }
  }

  void _ocean(Canvas c, double w, double h) {
    final foam = _fill(Colors.white, .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = preview ? 0.86 : .36;
    for (var i = 0; i < 6; i++) {
      final y = h * (.12 + i * .16);
      final crest = Path()..moveTo(0, y + 9);
      for (double x = 0; x < w; x += 44) {
        crest
          ..relativeCubicTo(17, 0, 20, -25, 39, -16)
          ..relativeCubicTo(-11, 0, -10, 16, 5, 16);
      }
      final wave = Path.from(crest)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      c.drawPath(wave, _fill(accent, .34));
      c.drawPath(crest, foam);
      for (double x = 0; x < w; x += 44) {
        for (var j = 0; j < 4; j++) {
          c.drawCircle(
            Offset(x + 34 + j * 2, y - 11 + math.cos(j * 2) * 2),
            1.3 - .21 * j,
            _fill(Colors.white, .8),
          );
        }
        for (int k = 1; k < 4; k++) {
          c.drawPath(
            Path()
              ..moveTo(x, y + 9 + k * 2)
              ..quadraticBezierTo(
                x + 18,
                y + 10 + k * 2,
                x + 27,
                y - 5 + k * 2,
              ),
            _line(.85, .45),
          );
        }
      }
    }
  }

  void _stars(Canvas canvas, double w, double h) {
    final paint = _fill(dark ? Colors.white : accent, 0.7);
    for (var i = 0; i < 52; i++) {
      canvas.drawCircle(
        Offset((i * 37 % 53) / 53 * w, (i * i * 7 % 61) / 61 * h),
        i % 6 == 0 ? 0.85 : 0.35,
        paint,
      );
    }
  }

  void _ribbons(Canvas canvas, double w, double h) {
    for (var i = 0; i < 3; i++) {
      final y = h * (0.3 + i * 0.18);
      final ribbon = Path()
        ..moveTo(0, y + 22)
        ..cubicTo(w * 0.22, y - 38, w * 0.68, y + 25, w, y - 29)
        ..lineTo(w, y + 4)
        ..cubicTo(w * 0.55, y + 37, w * 0.35, y - 21, 0, y + 34)
        ..close();
      final color = i == 1 ? const Color(0xFF9976FF) : accent;
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: preview ? 0.94 : 0.72),
            color.withValues(alpha: 0),
          ],
        ).createShader(ribbon.getBounds());
      canvas.drawPath(ribbon, paint);
    }
  }

  void _eclipse(Canvas canvas, double w, double h) {
    final center = Offset(w * 0.64, h * 0.39);
    final glow = RadialGradient(
      colors: [accent.withValues(alpha: 0.85), accent.withValues(alpha: 0)],
    ).createShader(Rect.fromCircle(center: center, radius: 43));
    canvas.drawCircle(center, 43, Paint()..shader = glow);
    canvas.drawCircle(center, 20, _fill(accent, 1));
    canvas.drawCircle(
      center + const Offset(-2, -1),
      19.5,
      Paint()..color = dark ? const Color(0xFF181521) : const Color(0xFFF5E7DA),
    );
    _spark(canvas, center + const Offset(18, 7), 6, Colors.white);
    for (final radius in [28.0, 37.0, 51.0]) {
      canvas.drawCircle(
        center + Offset.fromDirection(radius * .53, radius),
        radius * .047,
        _fill(accent, 1),
      );
      canvas.drawCircle(center, radius, _line(0.48, preview ? 0.9 : 0.23));
    }
  }

  void _dunes(Canvas canvas, double w, double h) {
    final sun = Offset(w * 0.68, h * 0.24);
    canvas.drawCircle(sun, 16, _fill(const Color(0xFFFFBC60), 0.44));
    canvas.drawCircle(sun, 12, _fill(const Color(0xFFFFAD52), 0.94));
    for (var i = 0; i < 4; i++) {
      final y = h * (0.28 + i * 0.17);
      final x = w * (i.isEven ? 0.29 : 0.78);
      final dune = Path()
        ..moveTo(0, y + 22)
        ..quadraticBezierTo(x * 0.6, y + 1, x, y)
        ..cubicTo(x + w * 0.09, y + 8, w * 0.93, y + 17, w, y + 18)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(dune, _fill(accent, 0.35 + i * 0.09));
      final slope = Path()
        ..moveTo(x, y)
        ..quadraticBezierTo(x - 3, y + 9, x + 13, y + 23)
        ..quadraticBezierTo(x * 0.45, y + 12, 0, y + 22)
        ..quadraticBezierTo(x * 0.6, y + 1, x, y);
      canvas.drawPath(slope, _fill(const Color(0xFFFFD68B), 0.56));
    }
  }

  void _landscape(Canvas canvas, double w, double h) {
    canvas.drawCircle(Offset(w * 0.72, h * .27), 11, _fill(Colors.white, .92));
    for (var i = 0; i < 4; i++) {
      final y = h * (0.44 + i * 0.145);
      final peak = i.isEven ? w * 0.32 : w * 0.71;
      final layer = Path()..moveTo(0, y);
      if (style == 'alpine') {
        layer
          ..lineTo(peak * 0.6, y - 8)
          ..lineTo(peak, y - 21)
          ..lineTo(peak + w * 0.14, y - 6)
          ..lineTo(w, y + 10);
      } else {
        final bend = i.isEven ? 23.0 : -23.0;
        layer.cubicTo(w * 0.38, y + bend, w * 0.68, y - bend, w, y - 5);
      }
      layer
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(layer, _fill(accent, 0.18 + i * 0.095));
      if (style == 'alpine') {
        canvas.drawPath(
          Path()
            ..moveTo(peak, y - 21)
            ..lineTo(peak + w * 0.07, y - 13.5)
            ..lineTo(peak, y - 16)
            ..lineTo(peak * 0.8, y - 14.5)
            ..close(),
          _fill(Colors.white, 0.75),
        );
      }
    }
    if (style == 'forest') {
      for (var i = 0; i < 14; i++) {
        final x = w * i / 13;
        final y = h * 0.53 + math.sin(i) * 6;
        final length = 14.0 + (i * 7 % 19);
        final pine = Path()
          ..moveTo(x, y - length)
          ..lineTo(x + length * 0.18, y - length * 0.42)
          ..lineTo(x + length * 0.1, y - length * 0.42)
          ..lineTo(x + length * 0.28, y)
          ..lineTo(x - length * 0.28, y)
          ..lineTo(x - length * 0.1, y - length * 0.42)
          ..lineTo(x - length * 0.18, y - length * 0.42)
          ..close();
        canvas.drawPath(pine, _fill(accent, 0.78));
        canvas.drawLine(
          Offset(x, y),
          Offset(x, y + length * .23),
          _line(.82, length * .05),
        );
      }
    }
  }

  void _blueprint(Canvas canvas, double w, double h) {
    final grid = _line(0.28, preview ? 0.85 : 0.18);
    for (var x = 0.0; x < w; x += 9) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), grid);
    }
    for (var y = 0.0; y < h; y += 9) {
      canvas.drawLine(Offset(0, y), Offset(w, y), grid);
    }
    final pen = _line(0.72, preview ? 1.8 : 0.42);
    for (final center in [
      Offset(w * 0.24, h * 0.26),
      Offset(w * 0.76, h * 0.72),
    ]) {
      canvas.drawCircle(center, 17, pen);
      canvas.drawRect(
        Rect.fromCenter(center: center, width: 34, height: 34),
        pen,
      );
      canvas.drawLine(
        center - const Offset(22, 22),
        center + const Offset(22, 22),
        pen,
      );
    }
  }

  void _terrazzo(Canvas canvas, double w, double h) {
    final random = math.Random(42);
    const count = 60;
    for (var i = 0; i < count; i++) {
      final x = (i % 5 + random.nextDouble()) / 5 * w;
      final y = (i ~/ 5 + random.nextDouble()) / (count / 5).ceil() * h;
      final radius = 2.5 + random.nextDouble() * 4.5;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(random.nextDouble() * math.pi);
      final color = switch (i % 3) {
        0 => accent,
        1 => const Color(0xFF28998A),
        _ => const Color(0xFFDF983E),
      };
      if (i % 4 == 1) {
        canvas.drawCircle(Offset.zero, radius * .76, _fill(color, .82));
      } else if (i % 4 == 2) {
        canvas.drawRect(
          Rect.fromLTWH(-radius, -radius * .3, radius * 1.7, radius * .6),
          _fill(color, .86),
        );
      } else {
        canvas.drawPath(
          Path()
            ..moveTo(-radius, 0)
            ..lineTo(radius * 0.2, -radius * 0.72)
            ..quadraticBezierTo(radius, 0, radius * 0.3, radius * 0.62)
            ..close(),
          _fill(color, 0.72),
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.style != style ||
      old.dark != dark ||
      old.preview != preview ||
      old.accent != accent;
}
