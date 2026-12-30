import 'package:material_ui/material_ui.dart';

const recordRed = Color(0xFFC8372D);

ThemeData memoraTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0F5C4D), brightness: b).copyWith(
    primary: dark ? const Color(0xFF7FD1BC) : const Color(0xFF0F5C4D),
    onPrimary: dark ? const Color(0xFF00382D) : Colors.white,
    surface: dark ? const Color(0xFF141715) : const Color(0xFFF8F6F1),
    surfaceContainerLow: dark ? const Color(0xFF1D211F) : Colors.white,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(backgroundColor: scheme.surface, scrolledUnderElevation: 0, centerTitle: false),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .6))),
    ),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: scheme.surfaceContainerLow, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Direction of the first strong letter, so Arabic, English and mixed lines each read correctly.
TextDirection directionOf(String s) {
  final m = RegExp(r'[A-Za-z\u00C0-\u024F\u0590-\u08FF\uFB1D-\uFEFC]').firstMatch(s);
  return m != null && m[0]!.codeUnitAt(0) >= 0x590 ? TextDirection.rtl : TextDirection.ltr;
}

/// Text from a conversation, laid out in its own language's direction.
class Spoken extends StatelessWidget {
  const Spoken(this.text, {super.key, this.style, this.maxLines});
  final String text;
  final TextStyle? style;
  final int? maxLines;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Text(text, style: style, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis, textDirection: directionOf(text), textAlign: TextAlign.start),
  );
}

String clock(num seconds) {
  final s = seconds.round();
  String two(int n) => n.toString().padLeft(2, '0');
  return s >= 3600 ? '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
}

String day(String iso) {
  final d = DateTime.parse(iso).toLocal(), now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return switch (days) { 0 => 'Today', 1 => 'Yesterday', _ => '${d.day} ${months[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}' };
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.icon, this.title, this.body, {super.key, this.action});
  final IconData icon;
  final String title, body;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 44, color: t.colorScheme.primary),
          const SizedBox(height: 16),
          Text(title, style: t.textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(body, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant), textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ]),
      ),
    );
  }
}
