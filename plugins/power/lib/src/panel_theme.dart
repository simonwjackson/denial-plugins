import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Gives the Material controls of a panel the look of the active shell theme.
/// Denial puts no Material theme above a plugin's panel, so without this they
/// take Flutter's own light one.
class ShellPanelTheme extends StatelessWidget {
  const ShellPanelTheme({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: shellPanelTheme(context.shellTheme, ShellDensity.of(context)),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// [shell]'s Material theme with each control in its role's colour: see
/// [ShellThemeRoles]. Plain text is the body step, [TextTheme.bodySmall] the
/// caption step in the second ink, [TextTheme.titleLarge] the title step.
ThemeData shellPanelTheme(ShellThemeData shell, ShellDensity density) {
  final base = shell.toMaterialTheme();
  final colors = shell.colors;
  final type = shell.type(density);
  final space = shell.space(density);
  final ground = colors.panelBackground.withValues(alpha: 1);
  TextStyle text(ShellTypeStep step, Color color) => step.style.copyWith(
    color: color,
    fontFamily: shell.paintedFontFamily,
    letterSpacing: 0,
  );
  final body = text(type.body, colors.panelText);
  // A disabled control keeps the Material theme's own faded colours.
  WidgetStateProperty<Color?> onOff(Color on, Color off) =>
      WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? null
            : states.contains(WidgetState.selected)
            ? on
            : off,
      );
  return base.copyWith(
    // Touch sizes: Flutter packs controls tighter on Linux.
    visualDensity: VisualDensity.standard,
    textTheme: base.textTheme.copyWith(
      titleLarge: text(type.title, colors.panelText),
      bodyMedium: body,
      bodySmall: text(type.caption, colors.textSecondary),
      labelLarge: body,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: shell.surface(ShellSurfaceTier.tier1),
        foregroundColor: colors.panelText,
        minimumSize: Size(0, space.xl),
      ).merge(base.filledButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: shell.tint)
          .merge(base.textButtonTheme.style),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: shell.tint),
    switchTheme: SwitchThemeData(
      trackColor: onOff(shell.onMark, shell.surface(ShellSurfaceTier.tier2)),
      thumbColor: onOff(shell.onMarkInk, colors.panelText),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 32,
      activeTrackColor: shell.level,
      inactiveTrackColor: colors.brightnessTrack,
      thumbColor: colors.panelText,
      overlayColor: shell.focusLine,
      trackShape: const _BarTrack(),
      thumbShape: _BarThumb(edge: ground),
      overlayShape: const _BarFocus(),
    ),
  );
}

const _thumb = Size(22, 30);

/// A bar as wide as the slider, filled up to the thumb, which stays inside it.
class _BarTrack extends SliderTrackShape with BaseSliderTrackShape {
  const _BarTrack();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final travel = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final bar = Rect.fromLTRB(
      travel.left - _thumb.width / 2,
      travel.top,
      travel.right + _thumb.width / 2,
      travel.bottom,
    );
    Paint paint(Color? disabled, Color? enabled) =>
        Paint()..color = Color.lerp(disabled, enabled, enableAnimation.value)!;
    final canvas = context.canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(bar, Radius.circular(bar.height / 2)))
      ..drawRect(
        bar,
        paint(
          sliderTheme.disabledInactiveTrackColor,
          sliderTheme.inactiveTrackColor,
        ),
      );
    canvas
      ..drawRect(
        switch (textDirection) {
          TextDirection.ltr => Rect.fromLTRB(
            bar.left,
            bar.top,
            thumbCenter.dx,
            bar.bottom,
          ),
          TextDirection.rtl => Rect.fromLTRB(
            thumbCenter.dx,
            bar.top,
            bar.right,
            bar.bottom,
          ),
        },
        paint(
          sliderTheme.disabledActiveTrackColor,
          sliderTheme.activeTrackColor,
        ),
      )
      ..restore();
  }
}

/// A tall thumb with an [edge] that parts it from the fill and the track.
class _BarThumb extends SliderComponentShape {
  const _BarThumb({required this.edge});

  final Color edge;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => _thumb;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final outer = _stadium(center, _thumb);
    context.canvas
      ..drawRRect(outer, Paint()..color = edge)
      ..drawRRect(
        outer.deflate(3),
        Paint()
          ..color = Color.lerp(
            sliderTheme.disabledThumbColor,
            sliderTheme.thumbColor,
            enableAnimation.value,
          )!,
      );
  }
}

/// A line round the thumb while it is held, hovered or has the focus. As high
/// as a touch target, which makes the slider that high.
class _BarFocus extends SliderComponentShape {
  const _BarFocus();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      Size(_thumb.width, kMinInteractiveDimension);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final color = sliderTheme.overlayColor!;
    context.canvas.drawRRect(
      _stadium(center, _thumb).inflate(2 * activationAnimation.value),
      Paint()
        ..color = color.withValues(alpha: color.a * activationAnimation.value),
    );
  }
}

RRect _stadium(Offset center, Size size) => RRect.fromRectAndRadius(
  Rect.fromCenter(center: center, width: size.width, height: size.height),
  Radius.circular(size.width / 2),
);
