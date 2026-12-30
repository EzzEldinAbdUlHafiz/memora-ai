import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'queue.dart';
import 'screens/home.dart';
import 'screens/welcome.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* { yield LicenseEntryWithLineBreaks(const ['IBM Plex Sans'], await rootBundle.loadString('assets/fonts/OFL.txt')); });
  final api = Api();
  await api.load();
  runApp(MemoraApp(api: api, queue: UploadQueue(api)));
}

class MemoraApp extends StatelessWidget {
  const MemoraApp({super.key, required this.api, required this.queue});
  final Api api;
  final UploadQueue queue;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: api,
    builder: (context, _) => MaterialApp(
      // A new key on sign-in or sign-out clears any open screens from the last account.
      key: ValueKey(api.signedIn),
      title: 'MEMORA AI',
      debugShowCheckedModeBanner: false,
      theme: memoraTheme(Brightness.light),
      darkTheme: memoraTheme(Brightness.dark),
      home: !api.onboarded ? Onboarding(api) : !api.signedIn ? SignIn(api) : Home(api: api, queue: queue),
    ),
  );
}
