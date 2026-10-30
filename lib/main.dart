import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/env.dart';
import 'core/theme/theme_mode.dart';
import 'features/grounds/data/contact_repository.dart';
import 'features/notifications/data/push_repository.dart';
import 'web/web_fonts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    Env.check();
  } on StateError catch (e) {
    runApp(_ConfigErrorApp(e.message));
    return;
  }
  // The website's typeface, fetched meanwhile (the phones have theirs).
  final webFonts = kIsWeb ? WebFonts.load() : null;
  await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabaseAnonKey);
  // The website counts its visits for admins (Settings -> Contacts and
  // bookings). Never holds up the page: a visit that fails isn't counted.
  if (kIsWeb) ContactRepository(Supabase.instance.client).recordSiteVisit().ignore();
  await PushRepository.initialize(); // does nothing without Firebase keys in config/dev.json
  // Dark, or light if chosen in Settings, before the first frame so it doesn't flash.
  final themeMode = await ThemeModeNotifier.saved();
  await webFonts;
  runApp(ProviderScope(
    overrides: [themeModeProvider.overrideWith(() => ThemeModeNotifier(themeMode))],
    child: const BhutanServicesApp(),
  ));
}

/// For developers: shows a config problem on screen instead of a blank app.
class _ConfigErrorApp extends StatelessWidget {
  final String message;

  const _ConfigErrorApp(this.message);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
          ),
        ),
      ),
    );
  }
}
