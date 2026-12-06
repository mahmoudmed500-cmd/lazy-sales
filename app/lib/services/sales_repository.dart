import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_config.dart';
import '../models/sale.dart';

class SalesRepository {
  SalesRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _startOfTodayIso {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    return start.toUtc().toIso8601String();
  }

  /// Live feed of today's sales, newest first. Supabase Realtime pushes INSERT,
  /// UPDATE and DELETE events into this stream.
  Stream<List<Sale>> watchToday() {
    return _client
        .from('sales')
        .stream(primaryKey: const ['id'])
        .gte('created_at', _startOfTodayIso)
        .order('created_at', ascending: false)
        .limit(AppConfig.feedLimit)
        .map(
          (rows) =>
              rows.map((row) => Sale.fromMap(row)).toList(growable: false),
        );
  }

  Future<List<Sale>> fetchToday() async {
    final rows = await _client
        .from('sales')
        .select()
        .gte('created_at', _startOfTodayIso)
        .order('created_at', ascending: false)
        .limit(AppConfig.feedLimit);

    return rows.map((row) => Sale.fromMap(row)).toList(growable: false);
  }

  Future<void> updateSale({
    required String id,
    required String itemName,
    required int quantity,
    required double price,
  }) async {
    await _client
        .from('sales')
        .update({'item_name': itemName, 'quantity': quantity, 'price': price})
        .eq('id', id);
  }

  Future<void> deleteSale(String id) async {
    await _client.from('sales').delete().eq('id', id);
  }
}
