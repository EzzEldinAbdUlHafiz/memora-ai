import 'package:material_ui/material_ui.dart';

// Each colour has one job: ink for text and main buttons, green for links to proof and ticked items,
// the mark only behind words that were really said, red only for recording and deleting.
ThemeData memoraTheme(Brightness b) {
  final dark = b == Brightness.dark;
  Color pick(int light, int night) => Color(dark ? night : light);
  final page = pick(0xFFF5F7F6, 0xFF111412), sheet = pick(0xFFFFFFFF, 0xFF1B201D), fill = pick(0xFFE9EDEB, 0xFF232926);
  final ink = pick(0xFF141A17, 0xFFECF0EE), second = pick(0xFF4B5651, 0xFFAFB8B3), muted = pick(0xFF5D6862, 0xFF8C9691);
  final green = pick(0xFF0F5C4D, 0xFF86D3BF), red = pick(0xFFC8372D, 0xFFCC3F35), line = ink.withValues(alpha: dark ? .12 : .1);
  final scheme = ColorScheme(
    brightness: b, primary: green, onPrimary: pick(0xFFFFFFFF, 0xFF0B1F1A), primaryContainer: pick(0xFFCFE8DF, 0xFF1F4A40), onPrimaryContainer: ink,
    secondary: green, onSecondary: page, error: pick(0xFFB42318, 0xFFF0897F), onError: page, surface: page, onSurface: ink, onSurfaceVariant: second,
    surfaceContainerLowest: sheet, surfaceContainerLow: sheet, surfaceContainer: sheet, surfaceContainerHigh: sheet, surfaceContainerHighest: fill, surfaceBright: pick(0xFFFFFFFF, 0xFF3A433F),
    tertiary: red, onTertiary: Colors.white, outline: muted, outlineVariant: line, inverseSurface: ink, onInverseSurface: page, inversePrimary: pick(0xFF86D3BF, 0xFF0F5C4D), shadow: Colors.black, scrim: Colors.black, surfaceTint: Colors.transparent,
  );
  // Letter spacing stays 0: any other value pulls joined Arabic letters apart.
  TextStyle type(double size, double height, [FontWeight w = FontWeight.w400, Color? c]) =>
    TextStyle(fontFamily: 'Plex', fontFamilyFallback: const ['PlexArabic'], fontSize: size, height: height / size, fontWeight: w, letterSpacing: 0, color: c ?? ink, leadingDistribution: TextLeadingDistribution.even);
  const semi = FontWeight.w600, medium = FontWeight.w500;
  final text = TextTheme(
    displayLarge: type(72, 84, medium), displayMedium: type(26, 34, semi), displaySmall: type(26, 34, semi),
    headlineLarge: type(26, 34, semi), headlineMedium: type(26, 34, semi), headlineSmall: type(26, 34, semi),
    titleLarge: type(22, 30, semi), titleMedium: type(20, 29, medium), titleSmall: type(15, 20, semi),
    bodyLarge: type(17, 27), bodyMedium: type(15, 23), bodySmall: type(13, 20, FontWeight.w400, muted),
    labelLarge: type(15, 20, semi), labelMedium: type(13, 16, medium), labelSmall: type(13, 16),
  );
  RoundedRectangleBorder round(double r) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    colorScheme: scheme, textTheme: text, fontFamily: 'Plex', fontFamilyFallback: const ['PlexArabic'], scaffoldBackgroundColor: page, splashFactory: NoSplash.splashFactory,
    highlightColor: ink.withValues(alpha: .06), hoverColor: ink.withValues(alpha: .04), focusColor: green.withValues(alpha: .14),
    dividerTheme: DividerThemeData(color: line, space: 1, thickness: 1),
    appBarTheme: AppBarTheme(backgroundColor: page, foregroundColor: ink, scrolledUnderElevation: 0, centerTitle: false, titleTextStyle: text.titleLarge),
    iconTheme: IconThemeData(color: ink, size: 22),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(iconSize: 22, minimumSize: const Size(48, 48), shape: round(12))),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: sheet, border: field(line), enabledBorder: field(line), focusedBorder: field(green, 2), errorBorder: field(scheme.error), focusedErrorBorder: field(scheme.error, 2),
      labelStyle: text.bodyMedium?.copyWith(color: second), floatingLabelStyle: text.bodyMedium?.copyWith(color: second), hintStyle: text.bodyMedium?.copyWith(color: muted), helperStyle: text.bodySmall, errorStyle: text.bodySmall?.copyWith(color: scheme.error)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 52), backgroundColor: ink, foregroundColor: page, disabledBackgroundColor: fill, disabledForegroundColor: muted, textStyle: text.labelLarge, shape: round(14))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48), foregroundColor: ink, side: BorderSide(color: muted), textStyle: text.labelLarge, shape: round(12))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: green, textStyle: text.labelLarge?.copyWith(fontWeight: medium), padding: const EdgeInsets.symmetric(horizontal: 12), shape: round(12))),
    checkboxTheme: CheckboxThemeData(shape: round(5), side: BorderSide(color: muted, width: 1.5), fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? green : Colors.transparent), checkColor: WidgetStatePropertyAll(scheme.onPrimary)),
    switchTheme: SwitchThemeData(trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent), thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? scheme.onPrimary : Colors.white), trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? green : muted)),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: page, modalBarrierColor: Colors.black.withValues(alpha: .45), constraints: const BoxConstraints(maxWidth: 520), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
    dialogTheme: DialogThemeData(backgroundColor: sheet, shape: round(20), titleTextStyle: text.titleLarge, contentTextStyle: text.bodyMedium?.copyWith(color: second)),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: ink, contentTextStyle: text.bodyMedium?.copyWith(color: page), actionTextColor: scheme.inversePrimary, shape: round(14), elevation: 0),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: green, linearTrackColor: fill, linearMinHeight: 2),
  );
}

extension Look on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get color => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  /// How long a movement takes, or nothing when the phone asks for less motion.
  Duration motion(int ms) => MediaQuery.disableAnimationsOf(this) ? Duration.zero : Duration(milliseconds: ms);
}

const easeOut = Cubic(.23, 1, .32, 1);
const figures = [FontFeature.tabularFigures()];

/// Direction of the first strong letter, so Arabic, English and mixed lines each read correctly.
TextDirection directionOf(String s) {
  final m = RegExp(r'[A-Za-z\u00C0-\u024F\u0590-\u08FF\uFB1D-\uFEFC]').firstMatch(s);
  return m != null && m[0]!.codeUnitAt(0) >= 0x590 ? TextDirection.rtl : TextDirection.ltr;
}

/// Keeps a name or title in its own direction, so an Arabic one can't scramble the date beside it.
String apart(String s) => '\u2068$s\u2069';

/// Text from a conversation, laid out in its own language's direction.
class Spoken extends StatelessWidget {
  const Spoken(this.text, {super.key, this.style, this.maxLines});
  final String text;
  final TextStyle? style;
  final int? maxLines;
  @override
  Widget build(BuildContext context) {
    final rtl = directionOf(text) == TextDirection.rtl, base = style ?? context.text.bodyMedium!;
    return SizedBox(width: double.infinity, child: Text(text, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis, textDirection: rtl ? TextDirection.rtl : TextDirection.ltr, textAlign: TextAlign.start,
      style: rtl && (base.height ?? 0) < 1.65 && (base.fontSize ?? 15) < 20 ? base.copyWith(height: 1.65) : base));
  }
}

/// Words that were really said, marked like a highlighter. Used for nothing else.
class Marked extends StatelessWidget {
  const Marked(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final style = context.text.bodyMedium!.copyWith(height: 2.05), dir = directionOf(text), scale = MediaQuery.textScalerOf(context);
    return CustomPaint(
      painter: _Marker(TextSpan(text: text, style: style), dir, scale, context.color.primaryContainer),
      child: SizedBox(width: double.infinity, child: Text(text, style: style, textDirection: dir, textAlign: TextAlign.start)),
    );
  }
}

class _Marker extends CustomPainter {
  _Marker(this.span, this.dir, this.scale, this.color);
  final TextSpan span;
  final TextDirection dir;
  final TextScaler scale;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = TextPainter(text: span, textDirection: dir, textScaler: scale)..layout(minWidth: size.width, maxWidth: size.width);
    final tall = scale.scale(span.style!.fontSize!) * 1.75;
    for (final l in p.computeLineMetrics()) {
      final middle = l.baseline - l.ascent + l.height / 2;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(l.left - 3, middle - tall / 2, l.width + 6, tall), const Radius.circular(4)), Paint()..color = color);
    }
    p.dispose();
  }
  @override
  bool shouldRepaint(_Marker old) => old.span != span || old.color != color || old.scale != scale;
}

/// Opens and closes something in place.
class Unfold extends StatelessWidget {
  const Unfold({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipRect(child: AnimatedSize(duration: context.motion(220), curve: easeOut, alignment: Alignment.topCenter, child: open ? child : const SizedBox(width: double.infinity)));
}

/// Gives way slightly under the finger.
class Press extends StatefulWidget {
  const Press({super.key, required this.child});
  final Widget child;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool down = false;
  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => down = true), onPointerUp: (_) => setState(() => down = false), onPointerCancel: (_) => setState(() => down = false),
    child: AnimatedScale(scale: down ? .97 : 1, duration: context.motion(120), curve: easeOut, child: widget.child),
  );
}

/// A tick box that lines up with the page edge and is easy to hit.
class Tick extends StatelessWidget {
  const Tick(this.value, this.onChanged, {super.key, this.label = 'Done'});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  @override
  Widget build(BuildContext context) => Transform.scale(scale: 1.25, child: Checkbox(value: value, semanticLabel: label, materialTapTargetSize: MaterialTapTargetSize.padded, onChanged: onChanged == null ? null : (v) => onChanged!(v!)));
}

/// A plain full-width row: something on the left, the text, and an optional control on the right.
class Line extends StatelessWidget {
  const Line({super.key, this.leading, required this.children, this.trailing, this.onTap, this.divided = false});
  final Widget? leading, trailing;
  final List<Widget> children;
  final VoidCallback? onTap;
  final bool divided;
  @override
  Widget build(BuildContext context) => Column(children: [
    if (divided) const Divider(indent: 20, endIndent: 20),
    InkWell(onTap: onTap, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ?leading,
      Expanded(child: Padding(padding: EdgeInsetsDirectional.only(start: leading == null ? 20 : 0, end: trailing == null ? 20 : 4, top: 11, bottom: 11), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children))),
      ?trailing,
    ])),
  ]);
}

class Heading extends StatelessWidget {
  const Heading(this.title, {super.key, this.note, this.trailing, this.top = 24});
  final String title;
  final String? note;
  final Widget? trailing;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.fromLTRB(20, top, trailing == null ? 20 : 8, 4), child: Row(textDirection: directionOf(title), children: [
    Flexible(fit: trailing == null ? FlexFit.loose : FlexFit.tight, child: Semantics(header: true, child: Text(title, textDirection: directionOf(title), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall))),
    if (note != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(note!, style: context.text.bodySmall)),
    ?trailing,
  ]));
}

class Tabs extends StatelessWidget {
  const Tabs(this.labels, this.index, this.onChanged, {super.key});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: DecoratedBox(
    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.color.outlineVariant))),
    child: Row(children: [for (final (i, l) in labels.indexed) Flexible(child: Padding(padding: const EdgeInsets.only(right: 24), child: Semantics(selected: i == index, button: true, child: InkWell(onTap: () => onChanged(i), child: AnimatedContainer(
      duration: context.motion(160), constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.only(top: 11, bottom: 9), decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: i == index ? context.color.onSurface : Colors.transparent))),
      child: Text(l, style: context.text.labelLarge?.copyWith(color: i == index ? null : context.color.outline)),
    )))))]),
  ));
}

const steps = {'transcribe': 'Transcribing', 'embed': 'Making it searchable', 'extract': 'Finding decisions and tasks'};

/// How far a recording has got. The three steps are the server's own.
class Steps extends StatelessWidget {
  const Steps(this.session, {super.key});
  final Map<String, dynamic> session;
  @override
  Widget build(BuildContext context) {
    final at = steps.keys.toList().indexOf('${session['stage']}'), waiting = session['status'] == 'queued' || at < 0;
    return Padding(padding: const EdgeInsets.only(top: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ExcludeSemantics(child: Row(children: [for (var i = 0; i < 3; i++) Expanded(child: AnimatedContainer(duration: context.motion(240), height: 4, margin: EdgeInsets.only(right: i < 2 ? 4 : 0), decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: i < at ? context.color.primary : i == at && !waiting ? context.color.primary.withValues(alpha: .4) : context.color.surfaceContainerHighest)))])),
      const SizedBox(height: 4),
      Text(waiting ? 'Waiting to start' : '${steps.values.elementAt(at)}, step ${at + 1} of 3', style: context.text.bodySmall),
    ]));
  }
}

/// The app's mark: a line from the left, a line from the right, and the words that were marked.
class Logo extends StatelessWidget {
  const Logo({super.key});
  @override
  Widget build(BuildContext context) => Semantics(label: 'MEMORA AI', image: true, child: ClipRRect(borderRadius: BorderRadius.circular(11), child: Image.asset('assets/icon.png', width: 48, height: 48, excludeFromSemantics: true)));
}

/// Asks for a short name. Returns null when cancelled or left empty.
Future<String?> askName(BuildContext context, String title, {String start = '', String? help}) async {
  final c = TextEditingController(text: start);
  final name = await showDialog<String>(context: context, builder: (d) => AlertDialog(
    title: Text(title),
    content: TextField(controller: c, autofocus: true, maxLength: 80, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(helperText: help, helperMaxLines: 2), onSubmitted: (v) => Navigator.pop(d, v)),
    actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save'))],
  ));
  return name == null || name.trim().isEmpty ? null : name.trim();
}

String clock(num seconds) {
  final s = seconds.round();
  String two(int n) => n.toString().padLeft(2, '0');
  return s >= 3600 ? '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
}

String lasted(num seconds) {
  final s = seconds.round(), m = (s / 60).round();
  return s < 60 ? '$s sec' : m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
}

String day(String iso) {
  final d = DateTime.parse(iso).toLocal(), now = DateTime.now();
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return switch (days) { 0 => 'Today', 1 => 'Yesterday', _ => '${d.day} ${months[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}' };
}
/// The same day inside a sentence.
String onDay(String iso) { final d = day(iso); return d == 'Today' || d == 'Yesterday' ? d.toLowerCase() : 'on $d'; }

/// The time of day, in the phone's own 12 or 24 hour style.
String hour(BuildContext context, String iso) =>
  MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(DateTime.parse(iso).toLocal()), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));

void say(BuildContext context, String message, {VoidCallback? undo}) {
  final m = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  m.showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 4), persist: false, action: undo == null ? null : SnackBarAction(label: 'Undo', onPressed: undo)));
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.title, this.body, {super.key, this.action});
  final String title, body;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Align(alignment: const Alignment(-1, -.3), child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
    Text(title, style: context.text.headlineSmall),
    const SizedBox(height: 4),
    Text(body, style: context.text.bodyMedium?.copyWith(color: context.color.onSurfaceVariant)),
    if (action != null) ...[const SizedBox(height: 20), action!],
  ]))));
}
