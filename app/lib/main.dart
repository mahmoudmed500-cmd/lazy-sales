import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/app_config.dart';
import 'core/app_theme.dart';
import 'models/shop_settings.dart';
import 'screens/config_error_screen.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';
import 'services/preferences_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  Object? supabaseError;
  if (AppConfig.hasSupabaseConfig) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabaseAnonKey,
      );
    } catch (error) {
      supabaseError = error;
      debugPrint('Supabase initialization failed: $error');
    }
  }

  final preferences = PreferencesService();
  ShopSettings? initialSettings;
  try {
    initialSettings = await preferences.load();
  } catch (error) {
    debugPrint('Could not read saved settings: $error');
  }

  runApp(
    VoiceSalesApp(
      initialSettings: initialSettings,
      preferences: preferences,
      supabaseError: supabaseError,
    ),
  );
}

class VoiceSalesApp extends StatefulWidget {
  const VoiceSalesApp({
    super.key,
    required this.initialSettings,
    required this.preferences,
    required this.supabaseError,
  });

  final ShopSettings? initialSettings;
  final PreferencesService preferences;
  final Object? supabaseError;

  @override
  State<VoiceSalesApp> createState() => _VoiceSalesAppState();
}

class _VoiceSalesAppState extends State<VoiceSalesApp> {
  ShopSettings? _settings;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
  }

  Future<void> _saveSettings(ShopSettings settings) async {
    await widget.preferences.save(settings);
    if (mounted) {
      setState(() => _settings = settings);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget home;
    if (!AppConfig.hasSupabaseConfig) {
      home = const ConfigErrorScreen();
    } else if (widget.supabaseError != null) {
      home = ConfigErrorScreen(initError: widget.supabaseError.toString());
    } else if (_settings == null) {
      home = SetupScreen(onSaved: _saveSettings);
    } else {
      home = HomeScreen(settings: _settings!, onSettingsChanged: _saveSettings);
    }

    return MaterialApp(
      title: 'lazy',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: home,
    );
  }
}
