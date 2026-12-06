import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../core/app_config.dart';
import '../models/sale.dart';
import '../models/shop_settings.dart';

class VoiceSaleException implements Exception {
  const VoiceSaleException(this.message);

  final String message;

  @override
  String toString() => message;
}

class VoiceSaleResult {
  const VoiceSaleResult({required this.transcript, required this.items});

  final String transcript;
  final List<Sale> items;

  int get itemCount =>
      items.fold<int>(0, (total, item) => total + item.quantity);

  double get total =>
      items.fold<double>(0, (total, item) => total + item.price);
}

class VoiceSaleApi {
  VoiceSaleApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<VoiceSaleResult> uploadSale({
    required ShopSettings settings,
    required String filePath,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const VoiceSaleException(
        'The recording file is missing. Please record again.',
      );
    }

    final uri = Uri.parse('${settings.backendUrl}/log-voice-sale');
    final mediaType = filePath.toLowerCase().endsWith('.aac')
        ? MediaType('audio', 'aac')
        : MediaType('audio', 'm4a');

    late final http.StreamedResponse response;
    try {
      final request = http.MultipartRequest('POST', uri)
        ..headers['X-Shop-Pin'] = settings.shopPin
        ..fields['logged_by'] = settings.userName
        ..files.add(
          await http.MultipartFile.fromPath(
            'audio',
            filePath,
            contentType: mediaType,
          ),
        );

      response = await _client.send(request).timeout(AppConfig.uploadTimeout);
    } on TimeoutException {
      throw const VoiceSaleException(
        'The server took too long to answer. Check the connection and retry.',
      );
    } on SocketException {
      throw const VoiceSaleException(
        'No connection to the server. Check Wi-Fi or mobile data and retry.',
      );
    } on http.ClientException {
      throw const VoiceSaleException(
        'Could not reach the server. Check the backend URL in Settings.',
      );
    }

    String body;
    try {
      body = await response.stream.bytesToString().timeout(
        const Duration(seconds: 30),
      );
    } on TimeoutException {
      throw const VoiceSaleException(
        'The server stopped responding while saving. Please retry.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw VoiceSaleException(_errorMessage(response.statusCode, body));
    }

    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected response.');
      }

      final rawItems = decoded['items'];
      final items = <Sale>[];
      if (rawItems is List) {
        for (final rawItem in rawItems) {
          if (rawItem is Map) {
            items.add(Sale.fromMap(Map<String, dynamic>.from(rawItem)));
          }
        }
      }

      return VoiceSaleResult(
        transcript: decoded['transcript']?.toString() ?? '',
        items: items,
      );
    } catch (_) {
      throw const VoiceSaleException(
        'The server sent an unexpected response. Please retry.',
      );
    }
  }

  String _errorMessage(int statusCode, String body) {
    String? detail;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['detail'] is String) {
        detail = decoded['detail'] as String;
      }
    } catch (_) {
      // Fall back to a friendly message below.
    }

    if (statusCode == 401 || statusCode == 403) {
      return 'Shop PIN rejected. Check it in Settings.';
    }
    if (statusCode == 413) {
      return 'That recording is too large. Keep clips under one minute.';
    }
    if (statusCode == 415) {
      return 'The server does not accept this audio format.';
    }
    if (statusCode == 422) {
      return detail ?? 'The server could not read that recording.';
    }
    if (statusCode == 429) {
      return 'Too many requests. Wait a moment and retry.';
    }
    if (statusCode >= 500) {
      return detail ?? 'Server error ($statusCode). Please retry.';
    }
    return detail ?? 'Upload failed ($statusCode). Please retry.';
  }

  static Future<bool> ping(String backendUrl) async {
    final client = http.Client();
    try {
      final response = await client
          .get(Uri.parse('$backendUrl/health'))
          // Render/Railway free tiers can take ~50s to wake from sleep.
          .timeout(const Duration(seconds: 55));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  void dispose() => _client.close();
}
