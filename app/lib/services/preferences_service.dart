import 'package:shared_preferences/shared_preferences.dart';

import '../models/shop_settings.dart';

class PreferencesService {
  static const String _nameKey = 'shop_user_name';
  static const String _backendUrlKey = 'shop_backend_url';
  static const String _pinKey = 'shop_pin';

  Future<ShopSettings?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_nameKey)?.trim() ?? '';
    final rawUrl = prefs.getString(_backendUrlKey)?.trim() ?? '';
    final pin = prefs.getString(_pinKey)?.trim() ?? '';

    if (name.isEmpty || rawUrl.isEmpty || pin.isEmpty) {
      return null;
    }

    final normalizedUrl = ShopSettings.normalizeBackendUrl(rawUrl);
    if (normalizedUrl == null) {
      return null;
    }

    return ShopSettings(
      userName: name,
      backendUrl: normalizedUrl,
      shopPin: pin,
    );
  }

  Future<void> save(ShopSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_nameKey, settings.userName.trim());
    await prefs.setString(_backendUrlKey, settings.backendUrl.trim());
    await prefs.setString(_pinKey, settings.shopPin.trim());
  }
}
