import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';

/// Sales report for the active business, based on the same recorded sales as checkout.
class ReportsPanel extends StatefulWidget {
  const ReportsPanel({super.key});

  @override
  State<ReportsPanel> createState() => _ReportsPanelState();
}

class _ReportsPanelState extends State<ReportsPanel> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final sales = controller.repo.sales(controller.activeBusinessId);
    final cutoff = DateTime.now().subtract(Duration(days: _days));
    final period = sales.where((sale) {
      final date = DateTime.tryParse(sale.timestamp);
      return date != null && !date.isBefore(cutoff);
    }).toList();
    final total = period.fold<int>(0, (sum, sale) => sum + sale.totalCents);
    final top = <String, int>{};
    final byDay = <String, int>{};
    for (final sale in period) {
      final date = DateTime.tryParse(sale.timestamp);
      if (date != null) {
        final key =
            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
        byDay.update(
          key,
          (value) => value + sale.totalCents,
          ifAbsent: () => sale.totalCents,
        );
      }
      for (final item in sale.items) {
        top.update(
          item.nameSnapshot,
          (value) => value + item.qty,
          ifAbsent: () => item.qty,
        );
      }
    }
    final ranked = top.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final bestDay = byDay.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Admin Panel',
          style: TextStyle(fontSize: 29, color: Color(0xFF625e5a)),
        ),
        const Text(
          'Sales report',
          style: TextStyle(fontSize: 13, color: AppColors.muted),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            for (final option in const [
              (7, 'This week'),
              (30, 'This month'),
              (365, 'This year'),
            ])
              ChoiceChip(
                label: Text(option.$2),
                selected: _days == option.$1,
                onSelected: (_) => setState(() => _days = option.$1),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (bestDay.isNotEmpty)
          Text(
            'Best day · ${bestDay.first.key} · ${moneyCents(bestDay.first.value)}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        if (byDay.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final entry
                    in (byDay.entries.toList()
                      ..sort((a, b) => a.key.compareTo(b.key))))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Tooltip(
                        message: '${entry.key}: ${moneyCents(entry.value)}',
                        child: Container(
                          height:
                              (entry.value /
                                      byDay.values.reduce(
                                        (a, b) => a > b ? a : b,
                                      ) *
                                      100)
                                  .clamp(5, 100)
                                  .toDouble(),
                          decoration: BoxDecoration(
                            color: AppColors.orange,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _metric('Total sales', moneyCents(total), '$_days day period'),
            _metric('Orders', '${period.length}', 'Completed checkouts'),
          ],
        ),
        const SizedBox(height: 18),
        const Text(
          'Top selling products',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        if (ranked.isEmpty)
          const EmptyState(
            title: 'No sales in this period',
            message: 'Completed checkouts will appear in this report.',
            icon: Icons.bar_chart_outlined,
            compact: true,
          )
        else
          for (final row in ranked.take(10))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(row.key),
              trailing: Text('${row.value} sold'),
            ),
      ],
    );
  }

  Widget _metric(String title, String value, String caption) => Container(
    width: 220,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFe5dacd)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 11, color: AppColors.muted),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w600),
        ),
        Text(
          caption,
          style: const TextStyle(fontSize: 10, color: AppColors.muted),
        ),
      ],
    ),
  );
}
