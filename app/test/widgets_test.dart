import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:voice_sales/models/sale.dart';
import 'package:voice_sales/widgets/edit_sale_dialog.dart';
import 'package:voice_sales/widgets/transcript_dialog.dart';

Sale _sale({String? transcript}) => Sale(
  id: 'sale-1',
  itemName: 'Câble iPhone',
  quantity: 2,
  price: 800,
  loggedBy: 'Mouhamed',
  rawTranscript: transcript,
  createdAt: DateTime(2026, 12, 6, 16, 41),
);

void main() {
  testWidgets('transcript dialog shows the stored text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TranscriptDialog(
            sale: _sale(transcript: 'deux câbles iPhone 400'),
          ),
        ),
      ),
    );

    expect(find.textContaining('deux câbles iPhone 400'), findsOneWidget);
    expect(find.text('Câble iPhone × 2'), findsOneWidget);
    expect(find.text('800 MRU'), findsOneWidget);
  });

  testWidgets('transcript dialog explains a missing transcript', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TranscriptDialog(sale: _sale())),
      ),
    );

    expect(find.textContaining('No transcript was stored'), findsOneWidget);
  });

  testWidgets('edit dialog saves changed price and quantity', (tester) async {
    SaleEditResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<SaleEditResult>(
                  context: context,
                  builder: (_) => EditSaleDialog(sale: _sale()),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '3');
    await tester.enterText(fields.at(2), '1200');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.isDelete, isFalse);
    expect(result!.quantity, 3);
    expect(result!.price, 1200);
  });

  testWidgets('edit dialog requires confirmation before delete', (
    tester,
  ) async {
    SaleEditResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<SaleEditResult>(
                  context: context,
                  builder: (_) => EditSaleDialog(sale: _sale()),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this sale?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.isDelete, isTrue);
  });
}
