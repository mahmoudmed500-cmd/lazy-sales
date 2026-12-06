class ShopSettings {
  const ShopSettings({
    required this.userName,
    required this.backendUrl,
    required this.shopPin,
  });

  final String userName;
  final String backendUrl;
  final String shopPin;

  bool get isComplete =>
      userName.trim().isNotEmpty &&
      backendUrl.trim().isNotEmpty &&
      shopPin.trim().isNotEmpty;

  /// Accepts "https://shop.example.com/", "shop.example.com" and
  /// "http://192.168.1.20:8000". Returns null when the URL is unusable.
  static String? normalizeBackendUrl(String raw) {
    var value = raw.trim();
    if (value.isEmpty) {
      return null;
    }
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'https://$value';
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty || !uri.hasScheme) {
      return null;
    }
    return value;
  }
}
