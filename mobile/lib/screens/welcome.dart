import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';

void openLegal(BuildContext context, String name) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LegalPage(name)));

class LegalPage extends StatelessWidget {
  const LegalPage(this.name, {super.key});
  final String name;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(name == 'privacy' ? 'Privacy policy' : 'Terms of use')),
    body: FutureBuilder(
      future: rootBundle.loadString('assets/$name.txt'),
      builder: (context, s) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        child: SelectionArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final block in (s.data ?? '').split('\n\n').where((b) => b.isNotEmpty)) ...[
            Semantics(header: true, child: Text(block.split('\n').first, style: context.text.titleSmall)),
            const SizedBox(height: 4),
            Text(block.split('\n').skip(1).join('\n').trim(), style: context.text.bodyMedium),
            const SizedBox(height: 20),
          ],
        ])),
      ),
    ),
  );
}

class Onboarding extends StatefulWidget {
  const Onboarding(this.api, {super.key});
  final Api api;
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  bool agreed = false;
  late final terms = TapGestureRecognizer()..onTap = () => openLegal(context, 'terms');
  late final privacy = TapGestureRecognizer()..onTap = () => openLegal(context, 'privacy');
  @override
  void dispose() { terms.dispose(); privacy.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final text = context.text, c = context.color, second = text.bodyMedium?.copyWith(color: c.onSurfaceVariant), strong = text.bodyMedium?.copyWith(fontWeight: FontWeight.w500);
    final link = TextStyle(decoration: TextDecoration.underline, color: c.primary, fontWeight: FontWeight.w500);
    return Scaffold(body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: Column(children: [
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 12), children: [
        Semantics(header: true, child: Text("Remember what was said, and who said they'd do it", style: text.headlineMedium)),
        const SizedBox(height: 16),
        DecoratedBox(decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.outlineVariant)), child: Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Who has the database migration?', style: second), Text('Ahmed, by tomorrow morning', style: text.titleMedium), const SizedBox(height: 4),
          const Marked('أحمد، ممكن تمسك الـ database migration؟ آه أكيد، هخلصها بكرة الصبح.'), const SizedBox(height: 4),
          Text('Example. Every answer shows its proof.', style: text.bodySmall),
        ]))),
        const SizedBox(height: 18),
        for (final (title, body) in const [
          ('No bot joins your call', 'Record with your phone, even when it is locked, or upload a file.'),
          ('Audio is deleted once transcribed', 'Personal and business memories stay apart.'),
          ('Everyone must agree first', 'Always tell people and get their agreement before you record them.'),
        ]) Padding(padding: const EdgeInsets.only(bottom: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: strong), Text(body, style: second)])),
      ])),
      Divider(color: c.outlineVariant),
      Padding(padding: const EdgeInsets.fromLTRB(12, 8, 20, 16), child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Tick(agreed, (v) => setState(() => agreed = v), label: 'I agree to the terms and the privacy policy'),
          Expanded(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => setState(() => agreed = !agreed), child: Padding(padding: const EdgeInsets.only(top: 12, bottom: 12), child: Text.rich(TextSpan(style: text.bodyMedium?.copyWith(height: 1.4), children: [
            const TextSpan(text: 'I agree to the '), TextSpan(text: 'terms', style: link, recognizer: terms), const TextSpan(text: ', and to my recordings being processed as the '), TextSpan(text: 'privacy policy', style: link, recognizer: privacy), const TextSpan(text: ' describes.'),
          ]))))),
        ]),
        Padding(padding: const EdgeInsets.only(left: 8), child: SizedBox(width: double.infinity, child: Press(child: FilledButton(onPressed: agreed ? widget.api.finishOnboarding : null, child: const Text('Continue'))))),
      ])),
    ])))));
  }
}

class SignIn extends StatefulWidget {
  const SignIn(this.api, {super.key});
  final Api api;
  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(), email = TextEditingController(), password = TextEditingController();
  bool creating = true, busy = false, hidden = true;
  String? error;
  @override
  void dispose() { name.dispose(); email.dispose(); password.dispose(); super.dispose(); }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() { busy = true; error = null; });
    try {
      await widget.api.signIn(email.text, password.text, name: creating ? name.text.trim() : null);
      TextInput.finishAutofillContext();
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> server() async {
    final c = TextEditingController(text: widget.api.base);
    final url = await showDialog<String>(context: context, builder: (d) => AlertDialog(
      title: const Text('Server address'),
      content: TextField(controller: c, keyboardType: TextInputType.url, autocorrect: false),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save'))],
    ));
    if (url == null) return;
    try { await widget.api.setServer(url); if (mounted) setState(() => error = null); } on ApiError catch (e) { if (mounted) setState(() => error = e.message); }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(actions: [IconButton(tooltip: 'Server address', onPressed: server, icon: const Icon(Icons.dns_outlined))]),
      body: SafeArea(child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: AutofillGroup(child: Form(key: form, child: ListView(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), children: [
        const Align(alignment: Alignment.centerLeft, child: Logo()),
        const SizedBox(height: 16),
        Semantics(header: true, child: Text(creating ? 'Create your account' : 'Sign in', style: t.textTheme.headlineMedium)),
        const SizedBox(height: 24),
        if (creating) ...[
          TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Name'), textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.name], validator: (v) => v!.trim().isEmpty ? 'Enter your name' : null),
          const SizedBox(height: 16),
        ],
        TextFormField(controller: email, decoration: const InputDecoration(labelText: 'Email'), keyboardType: TextInputType.emailAddress, autocorrect: false, textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.email], validator: (v) => v!.contains('@') ? null : 'Enter a valid email'),
        const SizedBox(height: 16),
        TextFormField(
          controller: password, obscureText: hidden, onFieldSubmitted: (_) => submit(), autofillHints: [creating ? AutofillHints.newPassword : AutofillHints.password],
          decoration: InputDecoration(labelText: 'Password', helperText: creating ? 'At least 10 characters' : null, suffixIcon: IconButton(tooltip: hidden ? 'Show password' : 'Hide password', onPressed: () => setState(() => hidden = !hidden), icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined))),
          validator: (v) => creating && v!.length < 10 ? 'Use at least 10 characters' : v!.isEmpty ? 'Enter your password' : null,
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: t.colorScheme.error)))),
        const SizedBox(height: 24),
        Press(child: FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Please wait…' : creating ? 'Create account' : 'Sign in'))),
        const SizedBox(height: 8),
        TextButton(onPressed: () => setState(() { creating = !creating; error = null; }), child: Text(creating ? 'I already have an account' : 'Create an account')),
      ])))))),
    );
  }
}
