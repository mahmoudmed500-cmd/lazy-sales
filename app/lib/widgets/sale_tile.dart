import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/sale.dart';

class SaleTile extends StatelessWidget {
  const SaleTile({
    super.key,
    required this.sale,
    required this.onTap,
    required this.onInfo,
  });

  final Sale sale;
  final VoidCallback onTap;
  final VoidCallback onInfo;

  IconData get _icon {
    final name = sale.itemName.toLowerCase();
    if (name.contains('câble') ||
        name.contains('cable') ||
        name.contains('chargeur') ||
        name.contains('charger')) {
      return Icons.cable_rounded;
    }
    if (name.contains('batterie') || name.contains('battery')) {
      return Icons.battery_charging_full_rounded;
    }
    if (name.contains('écran') ||
        name.contains('ecran') ||
        name.contains('screen')) {
      return Icons.smartphone_rounded;
    }
    if (name.contains('répar') ||
        name.contains('repar') ||
        name.contains('repair') ||
        name.contains('port')) {
      return Icons.build_circle_outlined;
    }
    if (name.contains('écouteur') ||
        name.contains('ecouteur') ||
        name.contains('casque') ||
        name.contains('headphone')) {
      return Icons.headphones_rounded;
    }
    return Icons.sell_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.8)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(_icon, size: 21, color: AppColors.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sale.itemName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _Pill(text: sale.loggedBy, color: AppColors.accent),
                          if (sale.quantity > 1)
                            _Pill(
                              text: '×${sale.quantity}',
                              color: AppColors.amber,
                            ),
                          Text(
                            formatTime(sale.createdAt),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatMoney(sale.price),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Tooltip(
                      message: 'What the AI heard',
                      child: InkWell(
                        onTap: onInfo,
                        borderRadius: BorderRadius.circular(20),
                        child: const Padding(
                          padding: EdgeInsets.all(5),
                          child: Icon(
                            Icons.info_outline_rounded,
                            size: 17,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
