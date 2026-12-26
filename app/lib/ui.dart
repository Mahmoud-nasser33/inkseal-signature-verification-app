// Inkseal look: theme (light and dark), semantic colors and the shared pieces every screen uses.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

const appName = 'Inkseal';
const tagline = 'Your signature, verified.';
const brandFont = 'Playfair'; // Playfair Display, bundled in assets/fonts (SIL Open Font License)

/// Brand colors that do not change with light or dark mode.
class Palette {
  static const navy = Color(0xFF0E1730); // deep ink
  static const indigo = Color(0xFF4636C9);
  static const violet = Color(0xFF7B3FE4);
  static const gold = Color(0xFFD9A526); // warm seal accent
  static const paper = Color(0xFFFCFBF7); // signatures are shown as ink on paper
  static const header = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, indigo, violet],
    stops: [0.0, 0.55, 1.0],
  );
}

/// Colors with a meaning (match, no match, lowest similarity), tuned for contrast in each theme.
@immutable
class Signals extends ThemeExtension<Signals> {
  final Color good, bad, lowest, lowestText;
  const Signals({required this.good, required this.bad, required this.lowest, required this.lowestText});

  static const light =
      Signals(good: Color(0xFF0C7A56), bad: Color(0xFFC3334E), lowest: Color(0xFFB8770A), lowestText: Color(0xFF8A5A00));
  static const dark =
      Signals(good: Color(0xFF5FD8A6), bad: Color(0xFFFF8B95), lowest: Color(0xFFF3BE5C), lowestText: Color(0xFFF3BE5C));

  @override
  Signals copyWith({Color? good, Color? bad, Color? lowest, Color? lowestText}) => Signals(
      good: good ?? this.good,
      bad: bad ?? this.bad,
      lowest: lowest ?? this.lowest,
      lowestText: lowestText ?? this.lowestText);

  @override
  Signals lerp(Signals? other, double t) => other == null
      ? this
      : Signals(
          good: Color.lerp(good, other.good, t)!,
          bad: Color.lerp(bad, other.bad, t)!,
          lowest: Color.lerp(lowest, other.lowest, t)!,
          lowestText: Color.lerp(lowestText, other.lowestText, t)!);
}

extension ThemeShortcuts on BuildContext {
  Signals get signals => Theme.of(this).extension<Signals>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}

/// Playfair Display at a given weight (it is a variable font, so the weight is set on its axis too).
TextStyle brand(TextStyle? base, {FontWeight weight = FontWeight.w700, bool italic = false}) =>
    (base ?? const TextStyle()).copyWith(
      fontFamily: brandFont,
      fontWeight: weight,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
    );

ThemeData inksealTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: Palette.indigo, brightness: brightness)
      .copyWith(tertiary: Palette.gold);
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final text = base.textTheme.copyWith(
    headlineLarge: brand(base.textTheme.headlineLarge),
    headlineMedium: brand(base.textTheme.headlineMedium),
    headlineSmall: brand(base.textTheme.headlineSmall),
  );
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    extensions: [dark ? Signals.dark : Signals.light],
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: dark ? 0.35 : 0.6)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: base.textTheme.titleMedium,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: base.textTheme.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: base.textTheme.labelLarge,
        foregroundColor: scheme.primary,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: dark ? 0.35 : 0.55),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: scheme.primary, width: 2)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 3,
      extendedTextStyle: base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.5), thickness: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

/// The brand name in Playfair Display italic.
class Wordmark extends StatelessWidget {
  final double size;
  const Wordmark({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) => Text(appName,
      style: brand(TextStyle(fontSize: size, color: Colors.white, height: 1.1, letterSpacing: -0.5), italic: true));
}

/// Gradient header with rounded bottom corners, used at the top of every screen.
class InkHeader extends StatelessWidget {
  final Widget title;
  final String? subtitle;
  final bool showBack;
  final List<Widget> actions;
  const InkHeader({super.key, required this.title, this.subtitle, this.showBack = false, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, // white status bar icons on the dark header
      child: Container(
        decoration: const BoxDecoration(
          gradient: Palette.header,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
        ),
        child: Stack(children: [
          const Positioned(right: -30, top: -10, child: _Flourish()),
          Positioned(
            left: 24,
            right: 24,
            bottom: 0,
            child: Container(
              height: 2,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                gradient: LinearGradient(colors: [
                  Colors.transparent,
                  Palette.gold.withValues(alpha: 0.65),
                  Colors.transparent,
                ]),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 8, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (showBack)
                    const BackButton(color: Colors.white)
                  else
                    const SizedBox(height: 48),
                  const Spacer(),
                  ...actions,
                ]),
                const SizedBox(height: 4),
                DefaultTextStyle(
                  style: context.text.headlineMedium!.copyWith(color: Colors.white),
                  child: title,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 8),
                  Text(subtitle!, style: context.text.bodyLarge!.copyWith(color: Colors.white.withValues(alpha: 0.78))),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// A faint signature stroke drawn into the header, echoing the app icon.
class _Flourish extends StatelessWidget {
  const _Flourish();

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(size: const Size(260, 150), painter: _FlourishPainter()));
}

class _FlourishPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var i = 0; i <= 200; i++) {
      final t = i / 200; // cursive loops: x briefly runs backwards, like handwriting
      final x = size.width * (0.05 + 0.9 * t) - 22 * math.sin(5 * math.pi * t);
      final y = size.height * 0.55 - 34 * math.cos(5 * math.pi * t) * (1 - 0.4 * t);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white.withValues(alpha: 0.08));
  }

  @override
  bool shouldRepaint(_FlourishPainter old) => false;
}

/// Step circle: a number while waiting, a check mark once done.
class StepBadge extends StatelessWidget {
  final String text;
  final bool done;
  const StepBadge(this.text, {super.key, this.done = false});

  @override
  Widget build(BuildContext context) {
    final color = done ? context.signals.good : context.colors.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: done
          ? Icon(Icons.check_rounded, size: 18, color: context.colors.surface)
          : Text(text, style: context.text.labelLarge!.copyWith(color: context.colors.onPrimary)),
    );
  }
}

/// Rounded label such as "Lowest".
class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const Pill(this.text, {super.key, required this.color, this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 16, color: color), const SizedBox(width: 4)],
          Text(text, style: context.text.labelMedium!.copyWith(color: color, fontWeight: FontWeight.w700)),
        ]),
      );
}

/// Ring that fills up to [percent] and shows the number in the middle.
/// The fill animates unless the phone's "Remove animations" setting is on.
class ScoreRing extends StatelessWidget {
  final double percent;
  final Color color;
  final double size, stroke;
  const ScoreRing({super.key, required this.percent, required this.color, this.size = 64, this.stroke = 6});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? percent : 0, end: percent.clamp(0, 100)),
      duration: still ? Duration.zero : const Duration(milliseconds: 1100),
      curve: Curves.easeOutExpo,
      builder: (context, value, _) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(value / 100, color, context.colors.outlineVariant, stroke),
          child: Center(
            child: Text('${value.round()}%',
                style: TextStyle(
                    fontSize: size * 0.25,
                    fontWeight: FontWeight.w700,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction, stroke;
  final Color color, track;
  _RingPainter(this.fraction, this.color, this.track, this.stroke);

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(ring, 0, 2 * math.pi, false, paint..color = track.withValues(alpha: 0.6));
    canvas.drawArc(ring, -math.pi / 2, 2 * math.pi * fraction, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.color != color || old.track != track;
}
