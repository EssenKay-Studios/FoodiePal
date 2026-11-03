import 'dart:math';

import 'package:flutter/material.dart';

import 'db.dart';


/// Colour roles, used the same way on every screen:
/// green marks the primary state and add actions (ring, selection, logged, +), orange is the calorie flame, red means over goal,
/// meals and macros each own a fixed colour, and everything else is neutral ink.
class Palette extends ThemeExtension<Palette> {
  final Color bg, card, border, track, ink, muted, green, greenSoft, flame, gain, over, button, onButton;
  final Color breakfast, lunch, dinner, snacks, carbs, protein, fat, fibre;

  const Palette({
    required this.bg,
    required this.card,
    required this.border,
    required this.track,
    required this.ink,
    required this.muted,
    required this.green,
    required this.greenSoft,
    required this.flame,
    required this.gain,
    required this.over,
    required this.button,
    required this.onButton,
    required this.breakfast,
    required this.lunch,
    required this.dinner,
    required this.snacks,
    required this.carbs,
    required this.protein,
    required this.fat,
    required this.fibre,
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
    flame: Color(0xFFF2643D),
    gain: Color(0xFF3B82F6),
    over: Color(0xFFDC2626),
    button: Color(0xFF1C2330),
    onButton: Color(0xFFFFFFFF),
    breakfast: Color(0xFFF59E0B),
    lunch: Color(0xFFF2643D),
    dinner: Color(0xFF8B5CF6),
    snacks: Color(0xFFEC4899),
    carbs: Color(0xFF0EA5E9),
    protein: Color(0xFF4F6BED),
    fat: Color(0xFF14B8A6),
    fibre: Color(0xFF84CC16),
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
    flame: Color(0xFFF5805F),
    gain: Color(0xFF60A5FA),
    over: Color(0xFFF87171),
    button: Color(0xFFF3F4F6),
    onButton: Color(0xFF171C26),
    breakfast: Color(0xFFFBBF24),
    lunch: Color(0xFFFB7F5C),
    dinner: Color(0xFFA78BFA),
    snacks: Color(0xFFF472B6),
    carbs: Color(0xFF38BDF8),
    protein: Color(0xFF818CF8),
    fat: Color(0xFF2DD4BF),
    fibre: Color(0xFFA3E635),
  );

  Color meal(String name) => switch (name) {
    'Breakfast' => breakfast,
    'Lunch' => lunch,
    'Dinner' => dinner,
    _ => snacks,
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
      error: c.over,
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

const longMonths = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

String shortMonthDay(DateTime d) => '${_months[d.month - 1]} ${d.day}';

/// Short-lived message. Without persist: false, a message with an action never times out.
void showToast(BuildContext context, String message, {VoidCallback? onUndo}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(message),
      persist: false,
      duration: Duration(seconds: onUndo == null ? 2 : 3),
      action: onUndo == null ? null : SnackBarAction(label: 'Undo', onPressed: onUndo),
    ),
  );

/// The Monogram logo, drawn so it can fill in as a loader: the green F builds, then the amber curve completes the P.
class LogoPainter extends CustomPainter {
  final double progress;
  const LogoPainter(this.progress);

  static const _paper = Color(0xFFF7F1DF), _empty = Color(0xFFE9E2CC), _green = Color(0xFF1F6A19), _amber = Color(0xFFE9A23B);

  double _part(double from, double to) => Curves.easeInOut.transform(((progress - from) / (to - from)).clamp(0.0, 1.0));

  void _draw(Canvas canvas, double stem, double top, double middle, double curve, Paint green, Paint amber) {
    if (stem > 0) canvas.drawLine(const Offset(190, 400), Offset(190, 400 - 282 * stem), green);
    if (top > 0) canvas.drawLine(const Offset(190, 145), Offset(190 + 100 * top, 145), green);
    if (middle > 0) canvas.drawLine(const Offset(190, 297), Offset(190 + 100 * middle, 297), green);
    if (curve > 0) canvas.drawArc(Rect.fromCircle(center: const Offset(290, 221), radius: 76), -pi / 2, pi * curve, false, amber);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 512);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 512, 512), const Radius.circular(112)), Paint()..color = _paper);
    Paint stroke(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 54;
    _draw(canvas, 1, 1, 1, 1, stroke(_empty), stroke(_empty));
    _draw(canvas, _part(0, 0.35), _part(0.3, 0.5), _part(0.42, 0.6), _part(0.6, 1), stroke(_green), stroke(_amber));
  }

  @override
  bool shouldRepaint(LogoPainter old) => old.progress != progress;
}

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

const List<(IconData, List<String>)> _foodIcons = [
  (
    Icons.rice_bowl_outlined,
    [
      'rice',
      'biryani',
      'biriyani',
      'pulao',
      'khichdi',
      'khichri',
      'poha',
      'upma',
      'oats',
      'oat',
      'muesli',
      'cereal',
      'cornflakes',
      'quinoa',
      'daliya',
      'granola',
    ],
  ),
  (Icons.emoji_food_beverage_outlined, ['tea', 'chai']),
  (Icons.local_cafe_outlined, ['coffee', 'latte', 'cappuccino', 'espresso']),
  (Icons.wine_bar_outlined, ['beer', 'wine', 'whisky', 'vodka', 'rum', 'alcoholic']),
  (
    Icons.local_drink_outlined,
    ['milk', 'lassi', 'buttermilk', 'juice', 'shake', 'smoothie', 'water', 'soda', 'cola', 'drink', 'nectar', 'curd', 'dahi', 'yogurt', 'raita'],
  ),
  (Icons.icecream_outlined, ['icecream', 'kulfi', 'gelato', 'sundae']),
  (Icons.cookie_outlined, ['biscuit', 'cookie', 'parle', 'cracker']),
  (
    Icons.cake_outlined,
    [
      'cake',
      'pastry',
      'pie',
      'muffin',
      'brownie',
      'jalebi',
      'gulab',
      'jamun',
      'rasgulla',
      'ladoo',
      'laddu',
      'barfi',
      'burfi',
      'halwa',
      'kheer',
      'chocolate',
      'sweet',
      'pudding',
      'candy',
      'payasam',
    ],
  ),
  (Icons.local_pizza_outlined, ['pizza']),
  (Icons.lunch_dining_outlined, ['burger', 'hamburger', 'sandwich', 'whopper', 'wrap', 'roll', 'vada pav']),
  (Icons.ramen_dining_outlined, ['noodle', 'pasta', 'maggi', 'spaghetti', 'macaroni', 'ramen', 'chow']),
  (Icons.egg_outlined, ['egg', 'omelette', 'omelet']),
  (Icons.set_meal_outlined, ['fish', 'prawn', 'salmon', 'tuna', 'shrimp', 'crab', 'lobster', 'pomfret', 'rohu']),
  (
    Icons.kebab_dining_outlined,
    ['chicken', 'mutton', 'lamb', 'beef', 'pork', 'meat', 'kebab', 'tikka', 'keema', 'turkey', 'sausage', 'bacon', 'ham', 'tandoori'],
  ),
  (
    Icons.bakery_dining_outlined,
    [
      'roti',
      'chapati',
      'chappatti',
      'phulka',
      'naan',
      'paratha',
      'parantha',
      'puri',
      'poori',
      'bread',
      'toast',
      'bhatura',
      'bun',
      'croissant',
      'thepla',
      'kulcha',
    ],
  ),
  (Icons.breakfast_dining_outlined, ['idli', 'dosa', 'uttapam', 'vada', 'dhokla', 'pancake', 'waffle', 'pesarattu']),
  (
    Icons.soup_kitchen_outlined,
    [
      'dal',
      'sambar',
      'rasam',
      'soup',
      'curry',
      'rajma',
      'rajmah',
      'chole',
      'chana',
      'masala',
      'kadhi',
      'gravy',
      'stew',
      'makhani',
      'korma',
      'paneer',
      'gram',
      'lentil',
    ],
  ),
  (Icons.fastfood_outlined, ['samosa', 'pakora', 'namkeen', 'bhujia', 'chips', 'fries', 'mixture', 'nachos', 'popcorn', 'momos', 'bhel', 'pani']),
  (Icons.grain_outlined, ['almond', 'cashew', 'peanut', 'walnut', 'pistachio', 'nut', 'seed', 'raisin', 'makhana', 'date']),
  (
    Icons.eco_outlined,
    [
      'apple',
      'banana',
      'mango',
      'orange',
      'papaya',
      'watermelon',
      'grape',
      'pomegranate',
      'guava',
      'pineapple',
      'fruit',
      'berry',
      'avocado',
      'salad',
      'spinach',
      'palak',
      'tomato',
      'cucumber',
      'carrot',
      'onion',
      'potato',
      'aloo',
      'broccoli',
      'cabbage',
      'gobi',
      'bhindi',
      'baingan',
      'brinjal',
      'sprouts',
      'vegetable',
      'leaves',
      'corn',
    ],
  ),
];

IconData foodIcon(String name) {
  final words = name.toLowerCase().split(RegExp(r'[^a-z]+')).map((w) => w.length > 3 && w.endsWith('s') ? w.substring(0, w.length - 1) : w).toSet();
  for (final (icon, keywords) in _foodIcons) {
    if (keywords.any(words.contains)) return icon;
  }
  return Icons.restaurant_outlined;
}

/// A simple food icon on a soft neutral tile.
class FoodThumb extends StatelessWidget {
  final String name;
  final double size;
  const FoodThumb(this.name, {super.key, this.size = 48});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: context.c.track, borderRadius: BorderRadius.circular(size * 0.26)),
    child: Icon(foodIcon(name), color: context.c.ink, size: size * 0.5),
  );
}

class SquareButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final Color? color;
  const SquareButton(this.icon, {super.key, required this.tooltip, this.onTap, this.size = 36, this.color});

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
          child: Icon(icon, size: size * 0.5, color: onTap == null ? context.c.border : (color ?? context.c.ink)),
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

/// Protein, carbs, fat and fibre of [e], each in its own colour; the same four everywhere a meal is summed.
class MacroLine extends StatelessWidget {
  final Entry e;
  const MacroLine(this.e, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final parts = [('P', e.protein, c.protein), ('C', e.carbs, c.carbs), ('F', e.fat, c.fat), ('Fi', e.fibre, c.fibre)];
    return Wrap(
      spacing: 14,
      runSpacing: 2,
      children: [
        for (final (label, grams, color) in parts)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Text('$label ${label == 'Fi' ? fibreText(grams) : grams.round()} g', style: context.type.labelMedium?.copyWith(fontFeatures: tabular)),
            ],
          ),
      ],
    );
  }
}
