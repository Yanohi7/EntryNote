part of 'wallpaper.dart';

// All sizes below are percentages of the short side of the canvas.
extension _Patterns on _ScenePainter {
  void _spark(Canvas c, Offset center, double r, Color color) {
    final p = Path()..moveTo(0, -r);
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2;
      p.quadraticBezierTo(
        r * 0.14 * (math.cos(a) + math.sin(a)),
        r * 0.14 * (math.sin(a) - math.cos(a)),
        r * math.cos(a),
        r * math.sin(a),
      );
    }
    c.drawPath(p.shift(center), _fill(color, 1));
  }

  void _bubbles(Canvas c, double w, double h) {
    final rng = math.Random(12);
    for (var i = 0; i < 36; i++) {
      final pt = Offset(w * rng.nextDouble(), h * rng.nextDouble());
      c.drawCircle(pt, 0.4 + rng.nextDouble() * 2, _fill(Colors.white, 0.32));
      if (i % 5 == 0) _spark(c, pt, 2.2, Colors.white);
    }
    for (final (x, y, r) in const [
      (0.09, 0.09, 14.0),
      (0.46, 0.08, 6.0),
      (0.82, 0.21, 22.0),
      (0.18, 0.36, 13.0),
      (0.37, 0.30, 4.0),
      (0.61, 0.43, 8.0),
      (0.95, 0.53, 10.0),
      (0.04, 0.63, 24.0),
      (0.37, 0.69, 6.0),
      (0.77, 0.78, 17.0),
      (0.47, 0.93, 13.0),
      (0.96, 0.98, 8.0),
    ]) {
      final pt = Offset(w * x, h * y);
      final rect = Rect.fromCircle(center: pt, radius: r);
      final ice = dark ? const Color(0xFF49E3FF) : const Color(0xFF00A3DD);
      const pink = Color(0xFFFF8BEB);
      c.drawCircle(
        pt,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.03),
              ice.withValues(alpha: 0.08),
              pink.withValues(alpha: 0.27),
              Colors.white.withValues(alpha: 0.43),
            ],
            stops: const [0, 0.65, 0.89, 1],
          ).createShader(rect),
      );
      c.drawCircle(
        pt,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.05
          ..shader = SweepGradient(
            colors: [
              ice,
              Colors.white,
              pink,
              Colors.white,
              ice,
              const Color(0xFFFFF7AD),
              pink,
              ice,
            ],
          ).createShader(rect),
      );
      for (final (angle, arc, rad, col) in [
        (3.8, 0.65, 0.8, Colors.white),
        (0.6, 0.93, 0.87, const Color(0xFFFFEFAD)),
        (1.6, 0.48, 0.86, pink),
      ]) {
        c.drawArc(
          Rect.fromCircle(center: pt, radius: r * rad),
          angle,
          arc,
          false,
          _fill(col, 0.94)
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.066
            ..strokeCap = StrokeCap.round,
        );
      }
      c.drawCircle(
        pt + Offset(-r * 0.74, -r * 0.24),
        r * 0.064,
        _fill(Colors.white, 1),
      );
      if (r > 14) _spark(c, pt + Offset(r * 0.75, -r * 0.66), 4, Colors.white);
    }
  }

  void _constellations(Canvas c, double w, double h) {
    _stars(c, w, h);
    final gold = dark ? const Color(0xFFFFE498) : const Color(0xFF965923);
    final moon = Offset(w * 0.75, h * 0.23);
    c.drawCircle(
      moon,
      27,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD990).withValues(alpha: 0.56),
            const Color(0x00FFDC91),
          ],
        ).createShader(Rect.fromCircle(center: moon, radius: 27)),
    );
    final crescent = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: moon, radius: 13)),
      Path()..addOval(
        Rect.fromCircle(center: moon + const Offset(5, -4), radius: 12),
      ),
    );
    c.drawPath(
      crescent,
      _fill(dark ? const Color(0xFFFFE396) : const Color(0xFFFFFBDD), 1),
    );
    _spark(c, moon + const Offset(6, -4), 4, Colors.white);
    final groups = [
      [
        Offset(.05 * w, .19 * h),
        Offset(.23 * w, .13 * h),
        Offset(.38 * w, .29 * h),
        Offset(.17 * w, .36 * h),
        Offset(.07 * w, .53 * h),
      ],
      [
        Offset(.96 * w, .43 * h),
        Offset(.79 * w, .54 * h),
        Offset(.85 * w, .67 * h),
        Offset(.56 * w, .75 * h),
        Offset(.68 * w, .93 * h),
        Offset(.97 * w, .87 * h),
      ],
      [
        Offset(0, .84 * h),
        Offset(.18 * w, .7 * h),
        Offset(.29 * w, .84 * h),
        Offset(.14 * w, .96 * h),
      ],
    ];
    for (final group in groups) {
      c.drawPath(
        Path()..addPolygon(group, false),
        _line(0.64, preview ? 0.72 : 0.26),
      );
      for (final (i, pt) in group.indexed) {
        _spark(c, pt, i.isEven ? 4.2 : 2.6, i.isEven ? gold : Colors.white);
        c.drawCircle(pt, 0.63, _fill(Colors.white, 1));
      }
    }
    for (final pos in [
      Offset(w * .47, h * .08),
      Offset(w * .33, h * .59),
      Offset(w * .95, h * .29),
    ]) {
      c.drawCircle(pos, 4, _line(.65, .32));
      _spark(c, pos, 6.2, gold);
    }
  }

  void _bows(Canvas c, double w, double h) {
    for (double i = 0; i < w; i += 12) {
      c.drawRect(Rect.fromLTWH(i, 0, 4, h), _fill(accent, .075));
      c.drawLine(Offset(i + 5.3, 0), Offset(i + 5.3, h), _line(.23, .36));
    }
    final ribbon = Path()
      ..moveTo(0, 0)
      ..cubicTo(6, -6, 13, -9, 14, -5)
      ..cubicTo(16, 5, 12, 8, 1, 2)
      ..close();
    final tail = Path()
      ..moveTo(0, 1)
      ..cubicTo(3, 6, 3, 12, 11, 14)
      ..lineTo(8, 15)
      ..lineTo(8.4, 18)
      ..cubicTo(1, 14, 3, 8, -1, 2)
      ..close();
    for (var row = 0; row < (h / 32).ceil(); row++) {
      for (double x = row.isEven ? 14 : 37; x < w + 10; x += 48) {
        c.save();
        c.translate(x, 12 + row * 32);
        c.rotate(row.isEven ? -.22 : .21);
        final size = (row + x.toInt() ~/ 48).isEven ? 1.05 : .74;
        c.scale(size);
        for (var j = 0; j < 2; j++) {
          final satin = Paint()
            ..shader = LinearGradient(
              colors: [
                dark ? const Color(0xFFBB315F) : const Color(0xFFAF1646),
                accent,
                dark ? const Color(0xFFFFCAE0) : const Color(0xFFFF889A),
                accent,
              ],
              stops: const [0, .38, .76, 1],
            ).createShader(const Rect.fromLTWH(0, -6, 15, 17));
          c.drawPath(tail, satin);
          c.drawPath(ribbon, satin);
          c.drawPath(
            Path()
              ..moveTo(1, 1)
              ..quadraticBezierTo(16, -2, 11, 4)
              ..quadraticBezierTo(9, 6, 1, 1),
            _fill(const Color(0xFF831333), .5),
          );
          c.drawPath(
            Path()
              ..moveTo(4, -2)
              ..quadraticBezierTo(11, -7, 12, -5),
            _fill(Colors.white, .68)
              ..style = PaintingStyle.stroke
              ..strokeWidth = .52,
          );
          c.scale(-1, 1);
        }
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-2.5, -1.8, 5, 5),
            const Radius.circular(1.8),
          ),
          _fill(accent, 1),
        );
        c.drawCircle(const Offset(-.6, -.3), .84, _fill(Colors.white, .7));
        c.restore();
        for (var i = 0; i < 3; i++) {
          c.drawCircle(
            Offset(x + 20 + i * 2, 17 + row * 32.0),
            .61,
            _fill(dark ? Colors.white : accent, .7),
          );
        }
      }
    }
  }

  void _petals(Canvas c, double w, double h) {
    final random = math.Random(16);
    final sakura = style == 'sakura';
    for (var i = 0; i < 24; i++) {
      final x = (i % 4 + random.nextDouble()) / 4 * w;
      final y = (i ~/ 4 + random.nextDouble()) / 6 * h;
      final radius = 4 + random.nextDouble() * 6;
      c.save();
      c.translate(x, y);
      c.rotate(random.nextDouble() * math.pi);
      c.scale(radius);
      if (sakura) {
        final flower = i % 3 == 0 || i == 2;
        final petal = Path()
          ..moveTo(0, 0)
          ..cubicTo(-.68, -.55, -.37, -1.22, 0, -.91)
          ..cubicTo(.37, -1.22, .68, -.55, 0, 0);
        final ink = Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              accent,
              dark ? const Color(0xFFF78FBC) : const Color(0xFFFFB4CA),
            ],
          ).createShader(petal.getBounds());
        for (var j = 0; j < (flower ? 5 : 1); j++) {
          c.drawPath(petal, ink);
          if (flower) {
            c.drawLine(
              Offset.zero,
              const Offset(0, -.44),
              _fill(Colors.white, .75)..strokeWidth = .03,
            );
            c.drawCircle(
              const Offset(0, -.44),
              .063,
              _fill(const Color(0xFFFFE6A7), 1),
            );
          }
          c.rotate(2 * math.pi / 5);
        }
      } else if (i.isEven) {
        final leaf = Path()
          ..moveTo(.15, 0)
          ..quadraticBezierTo(.5, -1.5, 1.7, -1.2)
          ..quadraticBezierTo(1.5, 0, .15, 0);
        for (var k = 0; k < 2; k++) {
          c.drawPath(
            leaf,
            _fill(
              dark ? const Color(0xFF60B696) : const Color(0xFF146555),
              .82,
            ),
          );
          c.rotate(2.5);
        }
        c.drawCircle(Offset.zero, 1.08, _fill(accent, .81));
        for (var j = 0; j < 12; j++) {
          c.rotate(2.39);
          final r = 1 - j * .068;
          final rect = Rect.fromCircle(center: Offset(0, -r * .12), radius: r);
          c.drawArc(
            rect,
            3.5,
            1.86,
            false,
            _fill(
                j.isEven ? const Color(0xFFFFB0A6) : const Color(0xFF870E37),
                .84,
              )
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = .125,
          );
        }
      } else {
        c.drawCircle(Offset.zero, .13, _fill(accent, .7));
      }
      c.restore();
    }
  }

  void _deco(Canvas c, double w, double h) {
    final pen = _line(.86, preview ? 0.76 : .32);
    for (var i = 0; i < h / 17 + 2; i++) {
      for (double x = i.isEven ? 0 : 17; x < w + 17; x += 34) {
        final y = i * 17.0;
        final center = Offset(x, y);
        for (final r in [17.0, 14.5, 6.0]) {
          c.drawArc(
            Rect.fromCircle(center: center, radius: r),
            math.pi,
            math.pi,
            false,
            pen,
          );
        }
        for (var j = 1; j < 8; j++) {
          final a = -math.pi * j / 8;
          c.drawLine(center, center + Offset.fromDirection(a, 14.5), pen);
        }
        c.drawCircle(center, 2, _fill(accent, .85));
      }
    }
  }

  void _notebook(Canvas canvas, double w, double h) {
    final ruling = _line(dark ? .45 : .56, preview ? .85 : .25);
    for (double y = 7; y < h; y += 7) {
      canvas.drawLine(Offset(0, y), Offset(w, y), ruling);
    }
    final margin = _fill(
      dark ? const Color(0xFFFF8296) : const Color(0xFFD03452),
      .85,
    )..strokeWidth = preview ? 1.25 : .4;
    final x = w * .14;
    canvas.drawLine(Offset(x, 0), Offset(x, h), margin);
  }

  void _honeycomb(Canvas canvas, double w, double h) {
    const radius = 12.0;
    final halfHeight = radius * math.sqrt(3) / 2;
    final edge = _line(.52, preview ? .68 : .26);
    final hexagon = Path()
      ..addPolygon([
        for (var corner = 0; corner < 6; corner++)
          Offset.fromDirection(math.pi * corner / 3, radius),
      ], true);
    for (var col = 0; col * radius * 1.5 < w + radius; col++) {
      final x = col * radius * 1.5;
      for (
        double y = col.isEven ? 0 : halfHeight;
        y < h + halfHeight;
        y += 2 * halfHeight
      ) {
        final tile = hexagon.shift(Offset(x, y));
        if ((col + y.round()) % 7 == 0) {
          canvas.drawPath(tile, _fill(accent, .22));
        }
        canvas.drawPath(tile, edge);
      }
    }
  }
}
