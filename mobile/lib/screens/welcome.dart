import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';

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
            Text(block.split('\n').first, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(block.split('\n').skip(1).join('\n').trim(), style: Theme.of(context).textTheme.bodyLarge),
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
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget point(IconData i, String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(i, color: t.colorScheme.primary),
        const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: t.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(body, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ])),
      ]),
    );
    return Scaffold(
      body: SafeArea(child: Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(24, 40, 24, 16), children: [
          Text('Remember every conversation', style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 32),
          point(Icons.mic_none_rounded, 'Record or upload', 'Capture a meeting with your phone, even with the screen locked. No bot joins your call.'),
          point(Icons.format_quote_rounded, 'Answers with proof', 'Ask in Arabic, English or both. Every answer shows the words it came from.'),
          point(Icons.lock_outline_rounded, 'Private by default', 'Audio is deleted after it is transcribed. Personal and business memories stay apart.'),
          point(Icons.groups_outlined, 'Everyone must agree', 'Always tell people and get their agreement before you record them.'),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 24, 16), child: Column(children: [
          CheckboxListTile(
            value: agreed,
            onChanged: (v) => setState(() => agreed = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('I agree to the terms, and to my recordings being processed as the privacy policy describes.'),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton(onPressed: () => openLegal(context, 'terms'), child: const Text('Read the terms')),
            TextButton(onPressed: () => openLegal(context, 'privacy'), child: const Text('Read the privacy policy')),
          ]),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: agreed ? widget.api.finishOnboarding : null, child: const Text('Continue'))),
        ])),
      ])),
    );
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
      body: SafeArea(child: AutofillGroup(child: Form(key: form, child: ListView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 24), children: [
        Text(creating ? 'Create your account' : 'Welcome back', style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 28),
        if (creating) ...[
          TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Name'), textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.name], validator: (v) => v!.trim().isEmpty ? 'Enter your name' : null),
          const SizedBox(height: 14),
        ],
        TextFormField(controller: email, decoration: const InputDecoration(labelText: 'Email'), keyboardType: TextInputType.emailAddress, autocorrect: false, textInputAction: TextInputAction.next, autofillHints: const [AutofillHints.email], validator: (v) => v!.contains('@') ? null : 'Enter a valid email'),
        const SizedBox(height: 14),
        TextFormField(
          controller: password, obscureText: hidden, onFieldSubmitted: (_) => submit(), autofillHints: [creating ? AutofillHints.newPassword : AutofillHints.password],
          decoration: InputDecoration(labelText: 'Password', helperText: creating ? 'At least 10 characters' : null, suffixIcon: IconButton(tooltip: hidden ? 'Show password' : 'Hide password', onPressed: () => setState(() => hidden = !hidden), icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined))),
          validator: (v) => creating && v!.length < 10 ? 'Use at least 10 characters' : v!.isEmpty ? 'Enter your password' : null,
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: t.colorScheme.error)))),
        const SizedBox(height: 24),
        FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Please wait…' : creating ? 'Create account' : 'Sign in')),
        const SizedBox(height: 8),
        TextButton(onPressed: () => setState(() { creating = !creating; error = null; }), child: Text(creating ? 'I already have an account' : 'Create an account')),
      ])))),
    );
  }
}
