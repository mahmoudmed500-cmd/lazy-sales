import 'package:flutter/material.dart';

import '../core/app_theme.dart';

class ConfigErrorScreen extends StatelessWidget {
  const ConfigErrorScreen({super.key, this.initError});

  final String? initError;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.settings_ethernet_rounded,
                    size: 54,
                    color: AppColors.amber,
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Supabase is not configured',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'The app needs your Supabase project URL and anon key at '
                    'build time. Rebuild it with these two values:',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const SelectableText(
                      'flutter run \\\n'
                      '  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co \\\n'
                      '  --dart-define=SUPABASE_ANON_KEY=YOUR-ANON-KEY',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        height: 1.55,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Use the same two --dart-define flags with '
                    'flutter build apk --release. The anon key is safe to '
                    'ship; never put the service_role key in the app.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: AppColors.textMuted,
                    ),
                  ),
                  if (initError != null) ...[
                    const SizedBox(height: 18),
                    Text(
                      'Initialization error: $initError',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.danger,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
