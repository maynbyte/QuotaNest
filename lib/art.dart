import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'model.dart';

class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 31});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BrandPainter(),
    );
  }
}

class _BrandPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 36.0;
    final bg = Paint()..color = const Color(0xFF5845E6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(11 * s)),
      bg,
    );
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4 * s;
    canvas.drawCircle(Offset(18 * s, 18 * s), 10 * s, ring);
    final tail = Paint()
      ..color = const Color(0xFF87F1CC)
      ..strokeWidth = 5 * s
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(Offset(17 * s, 17 * s), Offset(28 * s, 28 * s), tail);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class OrbitBackdrop extends StatelessWidget {
  const OrbitBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _OrbitPainter(),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = math.min(size.width * 0.48, 220.0);
    final scale = w / 160.0;
    canvas.save();
    canvas.translate(size.width - w * 0.88, size.height / 2 - 85 * scale);
    canvas.scale(scale, scale);
    canvas.translate(82, 84);
    canvas.rotate(32 * math.pi / 180);

    void ellipse(double rx, double ry, Color color, double opacity) {
      final p = Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), p);
    }

    ellipse(61, 84, const Color(0xFFAEA2FF), 0.38);
    ellipse(51, 72, const Color(0xFFCABFFF), 0.47);
    ellipse(40, 60, const Color(0xFFC3BAFF), 0.73);
    ellipse(29, 47, const Color(0xFFDBD6FF), 0.95);

    canvas.save();
    canvas.rotate(9 * math.pi / 180);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 36, height: 68),
      Paint()..color = const Color(0xFFADF9D9),
    );
    canvas.restore();

    canvas.drawCircle(const Offset(0, -72), 5.5, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(-40, 0), 4, Paint()..color = const Color(0xFFB5A9FF));
    canvas.drawCircle(const Offset(44, 36), 7, Paint()..color = const Color(0xFFADF9D9));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ProviderLogo extends StatelessWidget {
  final String provider;
  final double size;
  const ProviderLogo(this.provider, {super.key, this.size = 42});

  @override
  Widget build(BuildContext context) {
    final spec = providers[provider] ?? providers['custom']!;
    final color = Color(spec.colorValue);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark && (provider == 'copilot' || provider == 'cursor')
        ? const Color(0xFFB5B9E8)
        : color;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fg.withValues(alpha: dark ? 0.18 : 0.09),
        borderRadius: BorderRadius.circular(size * 0.33),
      ),
      alignment: Alignment.center,
      child: _glyph(provider, fg, size * 0.62),
    );
  }

  Widget _glyph(String p, Color c, double s) {
    if (p == 'cursor' || p == 'copilot' || p == 'deep') {
      final text = p == 'cursor' ? 'C' : p == 'copilot' ? 'GH' : 'D';
      return Text(
        text,
        style: TextStyle(
          color: c,
          fontWeight: FontWeight.w800,
          fontSize: text.length > 1 ? s * 0.62 : s * 0.78,
          height: 1,
        ),
      );
    }
    return CustomPaint(
      size: Size.square(s),
      painter: _LogoPainter(p, c),
    );
  }
}

class _LogoPainter extends CustomPainter {
  final String provider;
  final Color color;
  _LogoPainter(this.provider, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final sc = size.width / 32.0;
    canvas.save();
    canvas.scale(sc, sc);
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (provider) {
      case 'chat':
      case 'openai':
        stroke.strokeWidth = 2.1;
        for (var i = 0; i < 6; i++) {
          canvas.save();
          canvas.translate(16, 16);
          canvas.rotate(i * math.pi / 3);
          canvas.translate(-16, -16);
          final path = Path()
            ..moveTo(11.5, 18.6)
            ..lineTo(11.5, 9.5)
            ..arcToPoint(
              const Offset(25.7, 6.5),
              radius: const Radius.circular(7.5),
              clockwise: true,
            );
          canvas.drawPath(path, stroke);
          canvas.restore();
        }
        break;
      case 'claude':
        for (var i = 0; i < 16; i++) {
          canvas.save();
          canvas.translate(16, 16);
          canvas.rotate(i * 22.5 * math.pi / 180);
          canvas.translate(-16, -16);
          final x = 14.0 - (i % 3);
          final y = 1.0 + (i % 4);
          final path = Path()
            ..moveTo(15, 17)
            ..lineTo(x, y)
            ..lineTo(x + 3, y - 0.5)
            ..lineTo(17, 17)
            ..close();
          canvas.drawPath(path, fill);
          canvas.restore();
        }
        break;
      case 'gemini':
        final grad = Paint()
          ..shader = const LinearGradient(
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
            colors: [Color(0xFFE34F75), Color(0xFF8461EC), Color(0xFF119FEF)],
          ).createShader(const Rect.fromLTWH(0, 0, 32, 32));
        final path = Path()
          ..moveTo(16, 0)
          ..quadraticBezierTo(17, 14, 32, 16)
          ..quadraticBezierTo(17, 18, 16, 32)
          ..quadraticBezierTo(14, 18, 0, 16)
          ..quadraticBezierTo(14, 14, 16, 0)
          ..close();
        canvas.drawPath(path, grad);
        break;
      case 'codex':
        canvas.drawRRect(
          RRect.fromRectAndRadius(const Rect.fromLTWH(1, 3, 30, 26), const Radius.circular(8)),
          fill,
        );
        final w = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        final chev = Path()
          ..moveTo(8, 10)
          ..lineTo(14, 16)
          ..lineTo(8, 22);
        canvas.drawPath(chev, w);
        canvas.drawLine(const Offset(17, 21), const Offset(24, 21), w);
        break;
      case 'anthropic':
        final aPath = Path()
          ..fillType = PathFillType.evenOdd
          ..moveTo(0, 26)
          ..lineTo(9, 5)
          ..lineTo(15, 5)
          ..lineTo(24, 26)
          ..lineTo(18, 26)
          ..lineTo(16.2, 21)
          ..lineTo(8, 21)
          ..lineTo(6, 26)
          ..close()
          ..moveTo(10, 16)
          ..lineTo(14, 16)
          ..lineTo(12, 10)
          ..close()
          ..moveTo(18, 5)
          ..lineTo(23, 5)
          ..lineTo(32, 26)
          ..lineTo(27, 26)
          ..close();
        canvas.drawPath(aPath, fill);
        break;
      case 'router':
        stroke.strokeWidth = 2.8;
        final top = Path()
          ..moveTo(2, 16)
          ..lineTo(8, 16)
          ..quadraticBezierTo(12, 16, 16, 11)
          ..quadraticBezierTo(20, 6, 26, 6);
        final bot = Path()
          ..moveTo(8, 16)
          ..quadraticBezierTo(12, 16, 16, 21)
          ..quadraticBezierTo(20, 26, 26, 26);
        final arr1 = Path()
          ..moveTo(23, 2)
          ..lineTo(28, 6)
          ..lineTo(23, 10);
        final arr2 = Path()
          ..moveTo(23, 22)
          ..lineTo(28, 26)
          ..lineTo(23, 30);
        canvas.drawPath(top, stroke);
        canvas.drawPath(bot, stroke);
        canvas.drawPath(arr1, stroke);
        canvas.drawPath(arr2, stroke);
        break;
      case 'antigravity':
        stroke.strokeWidth = 4.6;
        final arc = Path()
          ..moveTo(3, 26)
          ..quadraticBezierTo(16, -12, 29, 26);
        canvas.drawPath(arc, stroke);
        break;
      default:
        final star = Path()
          ..moveTo(16, 1)
          ..lineTo(20, 12)
          ..lineTo(31, 16)
          ..lineTo(20, 20)
          ..lineTo(16, 31)
          ..lineTo(12, 20)
          ..lineTo(1, 16)
          ..lineTo(12, 12)
          ..close();
        canvas.drawPath(star, fill);
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) =>
      oldDelegate.provider != provider || oldDelegate.color != color;
}
