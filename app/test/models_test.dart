import 'package:flutter_test/flutter_test.dart';
import 'package:voice_sales/core/formatters.dart';
import 'package:voice_sales/models/sale.dart';
import 'package:voice_sales/models/shop_settings.dart';

void main() {
  group('Sale.fromMap', () {
    test('parses Supabase row with numeric and string values', () {
      final sale = Sale.fromMap({
        'id': 'sale-1',
        'item_name': 'Câble iPhone',
        'quantity': 2,
        'price': '400.50',
        'logged_by': 'Mouhamed',
        'raw_transcript': 'Deux câbles iPhone 400',
        'created_at': '2026-12-05T10:15:00+00:00',
      });

      expect(sale.id, 'sale-1');
      expect(sale.itemName, 'Câble iPhone');
      expect(sale.quantity, 2);
      expect(sale.price, 400.5);
      expect(sale.loggedBy, 'Mouhamed');
      expect(sale.rawTranscript, 'Deux câbles iPhone 400');
      expect(sale.createdAt.isUtc, isFalse);
    });

    test('falls back safely when price is missing', () {
      final sale = Sale.fromMap({
        'id': 'sale-2',
        'item_name': 'Réparation port',
        'quantity': 1,
        'price': null,
        'logged_by': 'Boss',
        'created_at': 'not-a-date',
      });

      expect(sale.price, 0);
      expect(sale.rawTranscript, isNull);
    });
  });

  group('ShopSettings.normalizeBackendUrl', () {
    test('adds https and removes trailing slashes', () {
      expect(
        ShopSettings.normalizeBackendUrl('shop.up.railway.app/'),
        'https://shop.up.railway.app',
      );
    });

    test('keeps http for local development', () {
      expect(
        ShopSettings.normalizeBackendUrl('http://192.168.1.20:8000/'),
        'http://192.168.1.20:8000',
      );
    });

    test('rejects empty and hostless values', () {
      expect(ShopSettings.normalizeBackendUrl(''), isNull);
      expect(ShopSettings.normalizeBackendUrl('https://'), isNull);
      expect(ShopSettings.normalizeBackendUrl('   '), isNull);
    });
  });

  test('formatMoney renders MRU amounts', () {
    expect(formatMoney(1500), '1,500 MRU');
    expect(formatMoney(400.5), '400.5 MRU');
  });
}
