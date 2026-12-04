import '../models/models.dart';

class ExpiringBatch {
  const ExpiringBatch({required this.product, required this.batch, required this.days});

  final Product product;
  final StockBatch batch;
  final int days;
}

int? daysUntilExpiry(String value, {DateTime? now}) {
  if (value.isEmpty) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return null;
  final today = now ?? DateTime.now();
  final start = DateTime(today.year, today.month, today.day);
  final expiry = DateTime(parsed.year, parsed.month, parsed.day);
  return expiry.difference(start).inDays;
}

List<ExpiringBatch> expiringBatches(Iterable<Product> products, {int withinDays = 30}) {
  final result = <ExpiringBatch>[];
  for (final product in products) {
    for (final batch in product.activeBatches) {
      final days = daysUntilExpiry(batch.expiryDate);
      if (batch.quantity > 0 && days != null && days <= withinDays) {
        result.add(ExpiringBatch(product: product, batch: batch, days: days));
      }
    }
  }
  result.sort((a, b) => a.days.compareTo(b.days));
  return result;
}

List<Product> productsNeedingExpiryCheck(Iterable<Product> products) => [
      for (final product in products)
        if (product.activeBatches.any((batch) => batch.quantity > 0 && daysUntilExpiry(batch.expiryDate) == null))
          product,
    ];

String nextExpiryLabel(Product product) {
  final batches = product.activeBatches.where((batch) => batch.quantity > 0).toList()
    ..sort((a, b) => (a.expiryDate.isEmpty ? '9999-99-99' : a.expiryDate)
        .compareTo(b.expiryDate.isEmpty ? '9999-99-99' : b.expiryDate));
  if (batches.isEmpty) return 'No stock';
  final batch = batches.first;
  final days = daysUntilExpiry(batch.expiryDate);
  if (days == null) return 'Expiry not recorded';
  if (days < 0) return 'Expired ${batch.expiryDate} · ${-days}d ago';
  if (days == 0) return 'Expires today · ${batch.expiryDate}';
  return 'Next expiry: ${batch.expiryDate} · ${days}d';
}

String formatExpiryDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

int? stockAgeDays(Product product, {DateTime? now}) {
  final raw = product.lastStockUpdateAt ?? product.createdAt;
  final date = raw == null ? null : DateTime.tryParse(raw);
  if (date == null) return null;
  return ((now ?? DateTime.now()).difference(date).inHours / 24).floor().clamp(0, 100000).toInt();
}
