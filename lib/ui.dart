import 'package:flutter/material.dart';

class Palette extends ThemeExtension<Palette> {
  final Color bg, card, border, track, ink, muted, green, greenSoft, button, onButton, carbs, protein, fat, flame;

  const Palette({
    required this.bg,
    required this.card,
    required this.border,
    required this.track,
    required this.ink,
    required this.muted,
    required this.green,
    required this.greenSoft,
    required this.button,
    required this.onButton,
    required this.carbs,
    required this.protein,
    required this.fat,
    required this.flame,
  });

  static const light = Palette(
    bg: Color(0xFFFAFAF8),
    card: Color(0xFFFFFFFF),
    border: Color(0xFFECEDEA),
    track: Color(0xFFEDEEEB),
    ink: Color(0xFF171C26),
    muted: Color(0xFF6B7280),
    green: Color(0xFF16A34A),
    greenSoft: Color(0xFFE6F6EC),
    button: Color(0xFF1C2330),
    onButton: Color(0xFFFFFFFF),
    carbs: Color(0xFF3B82F6),
    protein: Color(0xFF7C6FF0),
    fat: Color(0xFFF5A524),
    flame: Color(0xFFF2643D),
  );

  static const dark = Palette(
    bg: Color(0xFF0F1216),
    card: Color(0xFF181C22),
    border: Color(0xFF272C34),
    track: Color(0xFF2A3038),
    ink: Color(0xFFF3F4F6),
    muted: Color(0xFF9CA3AF),
    green: Color(0xFF34C766),
    greenSoft: Color(0xFF17301F),
    button: Color(0xFFF3F4F6),
    onButton: Color(0xFF171C26),
    carbs: Color(0xFF60A5FA),
    protein: Color(0xFF9D93F7),
    fat: Color(0xFFF7B84B),
    flame: Color(0xFFF5805F),
  );

  Color meal(String name) => switch (name) {
    'Breakfast' => flame,
    'Lunch' => green,
    'Dinner' => carbs,
    _ => protein,
  };

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 || other == null ? this : other;
}

extension PaletteContext on BuildContext {
  Palette get c => Theme.of(this).extension<Palette>()!;
  TextTheme get type => Theme.of(this).textTheme;
}

const tabular = [FontFeature.tabularFigures()];

ThemeData appTheme(Brightness b) {
  final c = b == Brightness.light ? Palette.light : Palette.dark;
  TextStyle text(double size, FontWeight w, Color color, [double height = 1.3]) =>
      TextStyle(fontFamily: 'Inter', fontSize: size, fontWeight: w, color: color, height: height);
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c.border),
  );
  final card = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
  return ThemeData(
    colorScheme: ColorScheme(
      brightness: b,
      primary: c.green,
      onPrimary: Colors.white,
      primaryContainer: c.greenSoft,
      onPrimaryContainer: c.ink,
      secondary: c.green,
      onSecondary: Colors.white,
      secondaryContainer: c.greenSoft,
      onSecondaryContainer: c.ink,
      error: c.flame,
      onError: Colors.white,
      surface: c.bg,
      onSurface: c.ink,
      onSurfaceVariant: c.muted,
      surfaceContainerLowest: c.card,
      surfaceContainerLow: c.card,
      surfaceContainer: c.card,
      surfaceContainerHigh: c.card,
      surfaceContainerHighest: c.track,
      outline: c.border,
      outlineVariant: c.border,
      surfaceTint: Colors.transparent,
    ),
    extensions: [c],
    fontFamily: 'Inter',
    scaffoldBackgroundColor: c.bg,
    textTheme: TextTheme(
      displayLarge: text(40, FontWeight.w700, c.ink, 1.1),
      displaySmall: text(30, FontWeight.w700, c.ink, 1.1),
      headlineLarge: text(28, FontWeight.w700, c.ink, 1.2),
      headlineSmall: text(22, FontWeight.w700, c.ink),
      titleLarge: text(18, FontWeight.w600, c.ink),
      titleMedium: text(15, FontWeight.w600, c.ink),
      bodyLarge: text(15, FontWeight.w400, c.ink, 1.45),
      bodyMedium: text(14, FontWeight.w400, c.ink, 1.45),
      bodySmall: text(12, FontWeight.w400, c.muted),
      labelLarge: text(14, FontWeight.w500, c.ink),
      labelMedium: text(13, FontWeight.w400, c.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: text(18, FontWeight.w600, c.ink),
    ),
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: c.ink),
    listTileTheme: ListTileThemeData(iconColor: c.ink, titleTextStyle: text(15, FontWeight.w500, c.ink), subtitleTextStyle: text(13, FontWeight.w400, c.muted)),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.button,
        foregroundColor: c.onButton,
        minimumSize: const Size(64, 54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: text(15, FontWeight.w600, c.onButton),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.ink,
        minimumSize: const Size(64, 48),
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: text(14, FontWeight.w600, c.ink),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: c.ink, textStyle: text(14, FontWeight.w500, c.ink)),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: c.border),
      backgroundColor: c.card,
      selectedColor: c.greenSoft,
      checkmarkColor: c.green,
      labelStyle: text(13, FontWeight.w500, c.ink),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: c.ink,
      unselectedLabelColor: c.muted,
      indicatorColor: c.green,
      dividerColor: c.border,
      labelStyle: text(14, FontWeight.w600, c.ink),
      unselectedLabelStyle: text(14, FontWeight.w500, c.muted),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.card,
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: BorderSide(color: c.green, width: 1.5)),
      labelStyle: text(14, FontWeight.w400, c.muted),
      hintStyle: text(14, FontWeight.w400, c.muted),
      helperStyle: text(12, FontWeight.w400, c.muted),
      suffixStyle: text(14, FontWeight.w400, c.muted),
    ),
    dialogTheme: DialogThemeData(backgroundColor: c.card, shape: card, titleTextStyle: text(18, FontWeight.w700, c.ink)),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.card,
      dragHandleColor: c.border,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.button,
      contentTextStyle: text(14, FontWeight.w500, c.onButton),
      actionTextColor: c.green,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.green, linearTrackColor: c.track, circularTrackColor: c.track),
  );
}

String commas(num value) => value.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String shortDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});

  @override
  Widget build(BuildContext context) => Material(
    color: context.c.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: context.c.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Stands in for a food photo: the food's first letter on a soft tile.
class FoodThumb extends StatelessWidget {
  final String name;
  final double size;
  const FoodThumb(this.name, {super.key, this.size = 48});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: context.c.greenSoft, borderRadius: BorderRadius.circular(size * 0.26)),
    child: Text(
      name.trim().isEmpty ? '' : name.trim()[0].toUpperCase(),
      style: context.type.titleLarge?.copyWith(color: context.c.green, fontSize: size * 0.4),
    ),
  );
}

class SquareButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  const SquareButton(this.icon, {super.key, required this.tooltip, this.onTap, this.size = 36});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: context.c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: context.c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Icon(icon, size: size * 0.5),
        ),
      ),
    ),
  );
}

/// A food row: thumb, name, portion, calories and one trailing action.
class FoodRow extends StatelessWidget {
  final String name, portion, kcal;
  final Widget? trailing;
  final VoidCallback? onTap;
  const FoodRow({super.key, required this.name, required this.portion, required this.kcal, this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          FoodThumb(name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.type.titleMedium),
                const SizedBox(height: 2),
                Text(portion, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.labelMedium),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(kcal, style: context.type.labelLarge?.copyWith(fontFeatures: tabular)),
          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
        ],
      ),
    ),
  );
}

class GoalBar extends StatelessWidget {
  final double value, goal;
  final Color color;
  final double height;
  const GoalBar(this.value, this.goal, this.color, {super.key, this.height = 6});

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: goal <= 0 ? 0 : (value / goal).clamp(0, 1),
    minHeight: height,
    color: color,
    backgroundColor: context.c.track,
    borderRadius: BorderRadius.circular(height),
  );
}

/// Pill-shaped segmented control.
class Segments extends StatelessWidget {
  final List<String> options;
  final int selected;
  final ValueChanged<int> onChanged;
  const Segments(this.options, {super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          for (final (i, o) in options.indexed)
            Expanded(
              child: Material(
                color: i == selected ? c.card : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onChanged(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      o,
                      textAlign: TextAlign.center,
                      style: context.type.labelLarge?.copyWith(
                        color: i == selected ? c.ink : c.muted,
                        fontWeight: i == selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Meta facts set apart by space.
class MetaLine extends StatelessWidget {
  final List<String> parts;
  const MetaLine(this.parts, {super.key});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 14, runSpacing: 2, children: [for (final p in parts) Text(p, style: context.type.labelMedium)]);
}
