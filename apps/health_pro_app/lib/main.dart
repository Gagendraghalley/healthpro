import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_membership/gym_membership.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:office/office.dart';
import 'package:sales_counter/sales_counter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Every module in this build. Adding a service: its package, one line here,
/// and its migration (supabase/migrations). Admins turn each on and off in
/// app_modules (Admin -> Modules).
const modules = <HealthProModule>[
  GymModule(),
  SalesModule(),
  OfficeModule(),
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final problem = Env.problem;
  if (problem != null) {
    runApp(StartupProblemApp(problem));
    return;
  }
  // The splash's logo (the dark one's when the app last opened in the dark)
  // is read while Supabase starts, so the first frame shows it and the launch
  // screen hands over without a blink.
  final splashLogo = ThemeModeController.shown().then((mode) => HealthProSplash.precacheLogo(onDark: mode == ThemeMode.dark));
  // Back from Google: noted before Supabase signs them in and clears the address.
  SignInReturn.noteStart();
  await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabaseAnonKey);
  // From here, what goes wrong reaches Admin -> App errors (release builds).
  ErrorReporter.install(Supabase.instance.client);
  final reduceMotion = await ReduceMotionController.saved();
  // Sounds on or off (Account -> Preferences); they load while the app starts.
  await UiSounds.load();
  // Whoever is still signed in opens in their own light or dark and colours;
  // a visitor in the light or dark last picked on this device.
  final signedIn = Supabase.instance.client.auth.currentUser?.id;
  final themeMode = await ThemeModeController.saved(signedIn);
  final themeColors = await ThemeColorsController.saved(signedIn);
  await splashLogo;
  runApp(
    ProviderScope(
      overrides: [
        registeredModulesProvider.overrideWithValue(modules),
        themeModeProvider.overrideWith(() => ThemeModeController(themeMode, signedIn)),
        reduceMotionProvider.overrideWith(() => ReduceMotionController(reduceMotion)),
        themeColorsProvider.overrideWith(() => ThemeColorsController(themeColors, signedIn)),
      ],
      child: const HealthProApp(),
    ),
  );
}
