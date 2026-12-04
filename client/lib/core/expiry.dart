import 'package:flutter/material.dart';

import '../models/models.dart';
import 'theme.dart';

class ExpiringProductBatch {
  const ExpiringProductBatch(this.product, this.batch, this.days);
  final Product product;
  final ProductBatch batch;
  final int days;
}

int? expiryDays(String value, {DateTime? now}) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return null;
  final today = now ?? DateTime.now();
  return DateTime(parsed.year, parsed.month, parsed.day)
      .difference(DateTime(today.year, today.month, today.day)).inDays;
}

List<ExpiringProductBatch> expiringBatches(Iterable<Product> products, {int withinDays = 30}) {
  final result = <ExpiringProductBatch>[];
  for (final product in products) {
    for (final batch in product.activeBatches) {
      final days = expiryDays(batch.expiryDate);
      if (batch.quantity > 0 && days != null && days <= withinDays) {
        result.add(ExpiringProductBatch(product, batch, days));
      }
    }
  }
  result.sort((a, b) => a.days.compareTo(b.days));
  return result;
}

List<Product> productsNeedingExpiryCheck(Iterable<Product> products) => [
      for (final product in products)
        if (product.activeBatches.any((batch) => batch.quantity > 0 && expiryDays(batch.expiryDate) == null)) product,
    ];

String nextExpiryLabel(Product product) {
  final batches = product.activeBatches.where((batch) => batch.quantity > 0).toList()
    ..sort((a, b) => (a.expiryDate.isEmpty ? '9999-99-99' : a.expiryDate)
        .compareTo(b.expiryDate.isEmpty ? '9999-99-99' : b.expiryDate));
  if (batches.isEmpty) return 'No stock';
  final batch = batches.first;
  final days = expiryDays(batch.expiryDate);
  if (days == null) return 'Expiry not recorded';
  if (days < 0) return 'Expired ${batch.expiryDate} · ${-days}d ago';
  if (days == 0) return 'Expires today · ${batch.expiryDate}';
  return 'Next expiry: ${batch.expiryDate} · ${days}d';
}

int? stockAgeDays(Product product, {DateTime? now}) {
  final raw = product.lastStockUpdateAt.isNotEmpty ? product.lastStockUpdateAt : product.createdAt;
  final date = DateTime.tryParse(raw);
  if (date == null) return null;
  return ((now ?? DateTime.now()).difference(date).inHours / 24).floor().clamp(0, 100000).toInt();
}

String formatExpiryDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class ExpiryDateField extends StatelessWidget {
  const ExpiryDateField({super.key, required this.value, required this.onChanged, this.label = 'Expiry date'});
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () async {
          final today = DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: value ?? today,
            firstDate: DateTime(today.year, today.month, today.day),
            lastDate: DateTime(today.year + 20),
            helpText: 'Choose the product expiry date',
          );
          if (picked != null) onChanged(picked);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18)),
          child: Text(value == null ? 'Choose date' : formatExpiryDate(value!),
              style: TextStyle(fontSize: 12, color: value == null ? AppColors.muted : AppColors.ink)),
        ),
      );
}
