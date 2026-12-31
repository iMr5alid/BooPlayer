import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' show AppScope;

/// The name this app goes by.
const appBrandName = 'BooPlayer';

/// Where this app's own source is, which its license asks it to offer.
const appSourceUrl = 'https://github.com/iMr5alid/BooPlayer';

/// The app's mark and name side by side, for the sign-in pages, the splash
/// and About.
class AppBrand extends StatelessWidget {
  final double height;

  const AppBrand({super.key, required this.height});

  @override
  Widget build(BuildContext context) {
    if (!AppScope.current.ownInterface) {
      return Image.asset('assets/images/logo_and_text.png', height: height);
    }
    return Semantics(
      label: appBrandName,
      image: true,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: FittedBox(
            // The name is in Latin letters, so the mark leads it from the
            // left in Arabic too.
            child: Row(
              textDirection: TextDirection.ltr,
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppMark(size: 56),
                const SizedBox(width: 14),
                Text(
                  appBrandName,
                  textDirection: TextDirection.ltr,
                  textScaler: TextScaler.noScaling,
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    color: AppColorScheme.onBackground,
                    fontSize: 40,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The mark on its own: a small ghost with Play cut out of it.
class AppMark extends StatelessWidget {
  final double size;
  final Color? color;

  const AppMark({super.key, required this.size, this.color});

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GhostPainter(color ?? AppColorScheme.accent),
  );
}

class _GhostPainter extends CustomPainter {
  final Color color;

  const _GhostPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 100 by 100 sheet.
    canvas.scale(size.width / 100, size.height / 100);
    // Even-odd, so the play sign inside the body is left empty.
    final ghost = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(14, 48)
      ..cubicTo(14, 26, 30, 8, 50, 8)
      ..cubicTo(70, 8, 86, 26, 86, 48)
      ..lineTo(86, 84)
      // Three scallops along the hem.
      ..cubicTo(86, 94, 74, 95, 68, 87)
      ..cubicTo(64, 81, 60, 81, 56, 87)
      ..cubicTo(53, 92, 47, 92, 44, 87)
      ..cubicTo(40, 81, 36, 81, 32, 87)
      ..cubicTo(26, 95, 14, 94, 14, 84)
      ..close()
      ..moveTo(41, 33)
      ..quadraticBezierTo(41, 28, 45.5, 30.5)
      ..lineTo(67, 43)
      ..quadraticBezierTo(71, 46, 67, 49)
      ..lineTo(45.5, 61.5)
      ..quadraticBezierTo(41, 64, 41, 59)
      ..close();
    canvas.drawPath(
      ghost,
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_GhostPainter old) => old.color != color;
}
