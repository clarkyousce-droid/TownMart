/// Data models parsed from the API payloads.
library;

import '../core/format.dart';

class BusinessRef {
  const BusinessRef({required this.id, required this.name, this.accent = ''});

  final String id;
  final String name;
  final String accent;

  factory BusinessRef.fromJson(Map<String, dynamic> json) => BusinessRef(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        accent: '${json['accent'] ?? ''}',
      );
}

class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.name,
    required this.email,
    required this.role,
    required this.active,
    required this.businessIds,
  });

  final String id;
  final String username;
  final String name;
  final String email;
  final String role;
  final bool active;
  final List<String> businessIds;

  bool get isAdmin => role == 'Admin';

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: '${json['id'] ?? ''}',
        username: '${json['username'] ?? ''}',
        name: '${json['name'] ?? ''}',
        email: '${json['email'] ?? ''}',
        role: '${json['role'] ?? 'Staff'}',
        active: json['active'] != false,
        businessIds: (json['businessIds'] as List?)
                ?.map((e) => '$e')
                .toList() ??
            const <String>[],
      );
}

class Profile {
  const Profile({required this.name, required this.email, required this.photo});

  final String name;
  final String email;
  final String photo;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
        name: '${json['name'] ?? 'Admin Name'}',
        email: '${json['email'] ?? ''}',
        photo: '${json['photo'] ?? ''}',
      );

  Map<String, dynamic> toJson() => {'name': name, 'email': email, 'photo': photo};
}

class Product {
  Product({
    required this.id,
    required this.businessId,
    required this.name,
    required this.category,
    required this.store,
    required this.emoji,
    required this.photo,
    required this.priceCents,
    required this.quantity,
    required this.lowStockThreshold,
    required this.createdAt,
    this.catalogListed = true,
    this.barcode = '',
    List<ProductBatch>? batches,
    this.lastStockUpdateAt = '',
  }) : batches = batches ?? <ProductBatch>[];

  final String id;
  final String businessId;
  final String name;
  final String category;
  final String store;
  final String emoji;
  final String photo;
  final int priceCents;
  final int quantity;
  final int lowStockThreshold;
  final String createdAt;
  final bool catalogListed;
  final String barcode;
  final List<ProductBatch> batches;
  final String lastStockUpdateAt;

  List<ProductBatch> get activeBatches {
    final active = batches.where((batch) => batch.quantity > 0).toList();
    if (active.isNotEmpty || quantity < 1) return active;
    return [ProductBatch(id: 'legacy-$id', quantity: quantity, expiryDate: '', receivedAt: createdAt)];
  }

  bool get isOut => quantity <= 0;

  /// "Active" / "Low stock" / "Out of stock" — the three statuses rendered in
  /// the original product table.
  String get status {
    if (quantity <= 0) return 'Out of stock';
    if (quantity <= lowStockThreshold) return 'Low stock';
    return 'Active';
  }

  bool get isLow => quantity > 0 && quantity <= lowStockThreshold;

  factory Product.fromJson(Map<String, dynamic> json) {
    final priceCents = json['priceCents'] is int
        ? json['priceCents'] as int
        : ((num.tryParse('${json['price'] ?? 0}') ?? 0) * 100).round();
    return Product(
      id: '${json['id'] ?? ''}',
      businessId: '${json['businessId'] ?? ''}',
      name: '${json['name'] ?? ''}',
      category: '${json['category'] ?? ''}',
      store: '${json['store'] ?? ''}',
      emoji: '${json['emoji'] ?? ''}',
      photo: '${json['photo'] ?? ''}',
      priceCents: priceCents,
      quantity: (num.tryParse('${json['quantity'] ?? 0}') ?? 0).toInt(),
      lowStockThreshold:
          (num.tryParse('${json['lowStockThreshold'] ?? 5}') ?? 5).toInt(),
      createdAt: '${json['createdAt'] ?? ''}',
      catalogListed: json['catalogListed'] != false,
      barcode: '${json['barcode'] ?? json['code'] ?? json['sku'] ?? ''}',
      batches: (json['batches'] as List?)?.map((entry) => ProductBatch.fromJson(Map<String, dynamic>.from(entry as Map))).toList() ?? <ProductBatch>[],
      lastStockUpdateAt: '${json['lastStockUpdateAt'] ?? ''}',
    );
  }
}

class ProductBatch {
  const ProductBatch({required this.id, required this.quantity, required this.expiryDate, required this.receivedAt});

  final String id;
  final int quantity;
  final String expiryDate;
  final String receivedAt;

  factory ProductBatch.fromJson(Map<String, dynamic> json) => ProductBatch(
        id: '${json['id'] ?? ''}',
        quantity: (num.tryParse('${json['quantity'] ?? 0}') ?? 0).toInt(),
        expiryDate: '${json['expiryDate'] ?? ''}',
        receivedAt: '${json['receivedAt'] ?? ''}',
      );
}

class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.userId,
    required this.userName,
    required this.role,
    required this.action,
    required this.details,
    required this.timestamp,
  });

  final String id;
  final String userId;
  final String userName;
  final String role;
  final String action;
  final String details;
  final String timestamp;

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
        id: '${json['id'] ?? ''}',
        userId: '${json['userId'] ?? ''}',
        userName: '${json['userName'] ?? ''}',
        role: '${json['role'] ?? ''}',
        action: '${json['action'] ?? ''}',
        details: '${json['details'] ?? ''}',
        timestamp: '${json['timestamp'] ?? json['date'] ?? ''}',
      );
}

class StaffRequest {
  StaffRequest({
    required this.id,
    required this.name,
    required this.type,
    required this.product,
    required this.quantity,
    required this.status,
    required this.date,
  });

  final String id;
  final String name;
  final String type;
  final String product;
  final int quantity;
  final String status;
  final String date;

  factory StaffRequest.fromJson(Map<String, dynamic> json) => StaffRequest(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? json['userName'] ?? ''}',
        type: '${json['type'] ?? ''}',
        product: '${json['product'] ?? ''}',
        quantity: (num.tryParse('${json['quantity'] ?? 1}') ?? 1).toInt(),
        status: '${json['status'] ?? 'pending'}',
        date: '${json['date'] ?? ''}',
      );
}

class Preferences {
  const Preferences({
    required this.compactCards,
    required this.lowStockThreshold,
  });

  final bool compactCards;
  final int lowStockThreshold;

  factory Preferences.fromJson(Map<String, dynamic> json) => Preferences(
        compactCards: json['compactCards'] == true,
        lowStockThreshold:
            (num.tryParse('${json['lowStockThreshold'] ?? 5}') ?? 5).toInt(),
      );
}

class ReportBucket {
  const ReportBucket({required this.label, required this.totalCents});

  final String label;
  final int totalCents;

  factory ReportBucket.fromJson(Map<String, dynamic> json) => ReportBucket(
        label: '${json['label'] ?? ''}',
        totalCents: (num.tryParse('${json['totalCents'] ?? 0}') ?? 0).toInt(),
      );
}

class TopSelling {
  const TopSelling({
    required this.rank,
    required this.name,
    required this.quantity,
    required this.amountCents,
  });

  final int rank;
  final String name;
  final int quantity;
  final int amountCents;

  factory TopSelling.fromJson(Map<String, dynamic> json) => TopSelling(
        rank: (num.tryParse('${json['rank'] ?? 0}') ?? 0).toInt(),
        name: '${json['name'] ?? ''}',
        quantity: (num.tryParse('${json['quantity'] ?? 0}') ?? 0).toInt(),
        amountCents: (num.tryParse('${json['amountCents'] ?? 0}') ?? 0).toInt(),
      );
}

class SalesReport {
  const SalesReport({
    required this.period,
    required this.periodLabel,
    required this.caption,
    required this.canGoNext,
    required this.totalSalesCents,
    required this.orderCount,
    required this.summaryText,
    required this.topSelling,
    required this.buckets,
    required this.hasSales,
  });

  final String period;
  final String periodLabel;
  final String caption;
  final bool canGoNext;
  final int totalSalesCents;
  final int orderCount;
  final String summaryText;
  final List<TopSelling> topSelling;
  final List<ReportBucket> buckets;
  final bool hasSales;

  factory SalesReport.fromJson(Map<String, dynamic> json) => SalesReport(
        period: '${json['period'] ?? 'week'}',
        periodLabel: '${json['periodLabel'] ?? ''}',
        caption: '${json['caption'] ?? ''}',
        canGoNext: json['canGoNext'] == true,
        totalSalesCents:
            (num.tryParse('${json['totalSalesCents'] ?? 0}') ?? 0).toInt(),
        orderCount: (num.tryParse('${json['orderCount'] ?? 0}') ?? 0).toInt(),
        summaryText: '${json['summaryText'] ?? ''}',
        topSelling: ((json['topSelling'] as List?) ?? const [])
            .map((e) => TopSelling.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        buckets: ((json['buckets'] as List?) ?? const [])
            .map((e) => ReportBucket.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        hasSales: json['hasSales'] == true,
      );
}

class BestDayProduct {
  const BestDayProduct({
    required this.id,
    required this.name,
    required this.days,
  });

  final String id;
  final String name;
  final List<int> days;

  int get total => days.fold<int>(0, (sum, value) => sum + value);

  int get bestValue => days.reduce((a, b) => a > b ? a : b);

  List<int> get bestIndexes => [
        for (var i = 0; i < days.length; i++)
          if (days[i] == bestValue) i,
      ];

  factory BestDayProduct.fromJson(Map<String, dynamic> json) =>
      BestDayProduct(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        days: ((json['days'] as List?) ?? const [])
            .map((e) => (num.tryParse('$e') ?? 0).toInt())
            .toList(),
      );
}

class BestDayReport {
  const BestDayReport({required this.products, required this.hasSales});

  final List<BestDayProduct> products;
  final bool hasSales;

  factory BestDayReport.fromJson(Map<String, dynamic> json) => BestDayReport(
        products: ((json['products'] as List?) ?? const [])
            .map((e) =>
                BestDayProduct.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        hasSales: json['hasSales'] == true,
      );
}

/// Result wrapper so screens can show the server's message verbatim.
class ApiResult<T> {
  const ApiResult.ok(this.value) : error = null;
  const ApiResult.fail(this.error) : value = null;

  final T? value;
  final String? error;

  bool get isOk => error == null;
}

/// Human label for each audit action, matching the badges in the history list.
String actionLabel(String action) => switch (action) {
      'LOGIN' => 'Signed in',
      'LOGOUT' => 'Signed out',
      'PRODUCT_ADDED' => 'Product added',
      'PRODUCT_EDITED' => 'Product edited',
      'PRODUCT_DELETED' => 'Product removed',
      'STOCK_ADDED' => 'Stock added',
      'STOCK_DEDUCTED' => 'Stock deducted',
      'CHECKOUT' => 'Checkout',
      'STOCK_REQUESTED' => 'Stock requested',
      'REQUEST_APPROVED' => 'Request approved',
      'REQUEST_DENIED' => 'Request denied',
      'ACCOUNT_CREATED' => 'Account created',
      'ACCOUNT_ENABLED' => 'Account enabled',
      'ACCOUNT_DISABLED' => 'Account disabled',
      'PASSWORD_RESET' => 'Password reset',
      'BUSINESS_ADDED' => 'Business added',
      'BUSINESS_RENAMED' => 'Business renamed',
      _ => action,
};

/// Badge colour per action family.
String actionTone(String action) => switch (action) {
      'CHECKOUT' => 'sale',
      'PRODUCT_ADDED' || 'STOCK_ADDED' => 'good',
      'PRODUCT_DELETED' || 'ACCOUNT_DISABLED' || 'REQUEST_DENIED' => 'bad',
      _ => 'neutral',
};

String moneyOf(num cents) => money(cents);
