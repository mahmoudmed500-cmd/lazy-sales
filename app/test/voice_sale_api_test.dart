import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voice_sales/models/shop_settings.dart';
import 'package:voice_sales/services/voice_sale_api.dart';

void main() {
  late Directory tempDir;
  late File audioFile;

  const settings = ShopSettings(
    userName: 'Mouhamed',
    backendUrl: 'https://voice-sales.example.com',
    shopPin: '2468',
  );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('voice_sales_test');
    audioFile = File('${tempDir.path}${Platform.pathSeparator}sale.m4a')
      ..writeAsBytesSync(const [1, 2, 3, 4]);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('parses items and transcript from a successful upload', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/log-voice-sale');
      expect(request.headers['X-Shop-Pin'], '2468');
      return http.Response(
        jsonEncode({
          'transcript': 'Deux câbles iPhone 400',
          'count': 1,
          'items': [
            {
              'id': 'sale-1',
              'item_name': 'Câble iPhone',
              'quantity': 2,
              'price': 400,
              'logged_by': 'Mouhamed',
              'raw_transcript': 'Deux câbles iPhone 400',
              'created_at': '2026-12-05T10:15:00+00:00',
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final api = VoiceSaleApi(client: client);
    final result = await api.uploadSale(
      settings: settings,
      filePath: audioFile.path,
    );

    expect(result.transcript, 'Deux câbles iPhone 400');
    expect(result.items, hasLength(1));
    expect(result.items.single.itemName, 'Câble iPhone');
    expect(result.itemCount, 2);
    expect(result.total, 400);
  });

  test('maps a rejected PIN to a friendly message', () async {
    final client = MockClient(
      (_) async => http.Response('{"detail":"Invalid PIN"}', 401),
    );

    final api = VoiceSaleApi(client: client);

    await expectLater(
      api.uploadSale(settings: settings, filePath: audioFile.path),
      throwsA(
        isA<VoiceSaleException>().having(
          (error) => error.message,
          'message',
          contains('PIN'),
        ),
      ),
    );
  });

  test('surfaces the server detail for a 5xx response', () async {
    final client = MockClient(
      (_) async => http.Response(
        '{"detail":"Sale was understood but could not be saved."}',
        502,
      ),
    );

    final api = VoiceSaleApi(client: client);

    await expectLater(
      api.uploadSale(settings: settings, filePath: audioFile.path),
      throwsA(
        isA<VoiceSaleException>().having(
          (error) => error.message,
          'message',
          contains('could not be saved'),
        ),
      ),
    );
  });

  test('rejects a missing recording before hitting the network', () async {
    var called = false;
    final client = MockClient((_) async {
      called = true;
      return http.Response('{}', 200);
    });

    final api = VoiceSaleApi(client: client);

    await expectLater(
      api.uploadSale(
        settings: settings,
        filePath: '${tempDir.path}${Platform.pathSeparator}missing.m4a',
      ),
      throwsA(isA<VoiceSaleException>()),
    );
    expect(called, isFalse);
  });
}
