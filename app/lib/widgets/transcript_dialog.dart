import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/sale.dart';

class TranscriptDialog extends StatelessWidget {
  const TranscriptDialog({super.key, required this.sale});

  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final transcript = sale.rawTranscript?.trim() ?? '';
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.graphic_eq_rounded, color: AppColors.accent, size: 22),
          SizedBox(width: 8),
          Expanded(child: Text('What the AI heard')),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: SelectableText(
                  transcript.isEmpty
                      ? 'No transcript was stored for this sale.'
                      : '“$transcript”',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    fontStyle: transcript.isEmpty
                        ? FontStyle.italic
                        : FontStyle.normal,
                    color: transcript.isEmpty
                        ? AppColors.textMuted
                        : AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _MetaRow(
                label: 'Item',
                value: '${sale.itemName} × ${sale.quantity}',
              ),
              _MetaRow(label: 'Total', value: formatMoney(sale.price)),
              _MetaRow(label: 'Logged by', value: sale.loggedBy),
              _MetaRow(label: 'When', value: formatTimestamp(sale.createdAt)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
