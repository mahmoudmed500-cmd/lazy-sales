class AppConfig {
  const AppConfig._();

  static const String appName = 'lazy';

  /// Passed at build time:
  /// flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  static bool get hasSupabaseConfig =>
      _isRealValue(supabaseUrl, 'YOUR-PROJECT') &&
      _isRealValue(supabaseAnonKey, 'YOUR-ANON-KEY') &&
      !supabaseUrl.contains('example.supabase.co') &&
      !supabaseAnonKey.startsWith('dummy-') &&
      (Uri.tryParse(supabaseUrl)?.host.isNotEmpty ?? false);

  static bool _isRealValue(String value, String placeholder) =>
      value.isNotEmpty && !value.contains(placeholder);

  static const Duration minRecording = Duration(milliseconds: 700);
  static const Duration maxRecording = Duration(seconds: 60);
  static const Duration uploadTimeout = Duration(seconds: 120);
  static const int feedLimit = 300;
}
