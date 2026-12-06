import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/shop_settings.dart';
import '../services/voice_sale_api.dart';

class ShopSettingsForm extends StatefulWidget {
  const ShopSettingsForm({
    super.key,
    required this.onSubmit,
    this.initial,
    this.submitLabel = 'Save',
  });

  final ShopSettings? initial;
  final String submitLabel;
  final Future<void> Function(ShopSettings settings) onSubmit;

  @override
  State<ShopSettingsForm> createState() => _ShopSettingsFormState();
}

class _ShopSettingsFormState extends State<ShopSettingsForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initial?.userName ?? '',
  );
  late final TextEditingController _urlController = TextEditingController(
    text: widget.initial?.backendUrl ?? '',
  );
  late final TextEditingController _pinController = TextEditingController(
    text: widget.initial?.shopPin ?? '',
  );

  bool _showPin = false;
  bool _saving = false;
  bool _testing = false;
  String? _testMessage;
  bool _testSucceeded = false;
  String? _submitError;

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final normalizedUrl = ShopSettings.normalizeBackendUrl(_urlController.text);
    if (normalizedUrl == null) {
      return;
    }

    setState(() {
      _saving = true;
      _submitError = null;
    });

    try {
      await widget.onSubmit(
        ShopSettings(
          userName: _nameController.text.trim(),
          backendUrl: normalizedUrl,
          shopPin: _pinController.text.trim(),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _submitError = 'Could not save these settings. Please retry.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _testConnection() async {
    FocusScope.of(context).unfocus();
    final normalizedUrl = ShopSettings.normalizeBackendUrl(_urlController.text);
    if (normalizedUrl == null) {
      setState(() {
        _testSucceeded = false;
        _testMessage = 'Enter a valid backend URL first.';
      });
      return;
    }

    setState(() {
      _testing = true;
      _testMessage = null;
    });

    final ok = await VoiceSaleApi.ping(normalizedUrl);
    if (!mounted) {
      return;
    }
    setState(() {
      _testing = false;
      _testSucceeded = ok;
      _testMessage = ok
          ? 'Server is online.'
          : 'Server did not answer. If it was asleep, wait a minute and test again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _testing;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Your name',
              hintText: 'Mouhamed or Boss',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            validator: (value) {
              final name = value?.trim() ?? '';
              if (name.isEmpty) {
                return 'Enter the name that will appear on sales.';
              }
              if (name.length > 60) {
                return 'Keep the name under 60 characters.';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _urlController,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Backend URL',
              hintText: 'https://voice-sales.up.railway.app',
              prefixIcon: Icon(Icons.link_rounded),
              helperText:
                  'The Railway, Render, or local URL of the FastAPI server.',
            ),
            validator: (value) {
              if (ShopSettings.normalizeBackendUrl(value ?? '') == null) {
                return 'Enter a valid URL, for example https://shop.up.railway.app';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _pinController,
            obscureText: !_showPin,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Shop PIN',
              hintText: 'The PIN set in SHOP_PIN',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                tooltip: _showPin ? 'Hide PIN' : 'Show PIN',
                onPressed: () => setState(() => _showPin = !_showPin),
                icon: Icon(
                  _showPin
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            onFieldSubmitted: (_) {
              if (!busy) {
                _submit();
              }
            },
            validator: (value) {
              if ((value ?? '').trim().isEmpty) {
                return 'Enter the shop PIN.';
              }
              return null;
            },
          ),
          const SizedBox(height: 8),
          const Text(
            'This must match the SHOP_PIN value on the backend.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
          ),
          if (_testMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: (_testSucceeded ? AppColors.accent : AppColors.danger)
                    .withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    _testSucceeded
                        ? Icons.check_circle_outline_rounded
                        : Icons.error_outline_rounded,
                    size: 18,
                    color: _testSucceeded ? AppColors.accent : AppColors.danger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _testMessage!,
                      style: TextStyle(
                        fontSize: 12,
                        color: _testSucceeded
                            ? AppColors.accent
                            : AppColors.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_submitError != null) ...[
            const SizedBox(height: 12),
            Text(
              _submitError!,
              style: const TextStyle(fontSize: 12.5, color: AppColors.danger),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : _testConnection,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_tethering_rounded, size: 18),
                  label: Text(_testing ? 'Testing…' : 'Test server'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: busy ? null : _submit,
                  child: _saving
                      ? const SizedBox(
                          width: 19,
                          height: 19,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Color(0xFF03271C),
                          ),
                        )
                      : Text(widget.submitLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
