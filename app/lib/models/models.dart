/// Data models ported from the shapes documented in `README.md` and produced
/// by `app.js`. Every model round-trips to the same JSON keys the web app used,
/// so demo data stays compatible.
library;

class BusinessPreferences {
  const BusinessPreferences({
    this.compactCards = false,
    this.lowStockThreshold = 5,
  });

  final bool compactCards;
  final int lowStockThreshold;

  factory BusinessPreferences.fromJson(Map<String, dynamic> json) =>
      BusinessPreferences(
        compactCards: json['compactCards'] == true,
        lowStockThreshold: (json['lowStockThreshold'] as num?)?.toInt() ?? 5,
      );

  Map<String, dynamic> toJson() => {
    'compactCards': compactCards,
    'lowStockThreshold': lowStockThreshold,
  };

  BusinessPreferences copyWith({bool? compactCards, int? lowStockThreshold}) =>
      BusinessPreferences(
        compactCards: compactCards ?? this.compactCards,
        lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      );
}

class Category {
  Category({required this.id, required this.businessId, required this.name});

  final String id;
  final String businessId;
  final String name;

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: json['id'] as String? ?? '',
    businessId: json['businessId'] as String? ?? '',
    name: json['name'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'businessId': businessId,
    'name': name,
  };
}

class Product {
  Product({
    required this.id,
    required this.businessId,
    required this.name,
    required this.category,
    this.store = '',
    this.priceCents = 0,
    this.quantity = 0,
    this.lowStockThreshold,
    this.photo,
    this.emoji,
    this.code,
    this.barcode = '',
    this.catalogListed = true,
    this.checkoutQuantity,
    this.createdAt,
    List<StockBatch>? batches,
    this.lastStockUpdateAt,
  }) : batches = batches ?? <StockBatch>[];

  final String id;
  final String businessId;
  final String name;
  final String category;
  final String store;
  final int priceCents;
  final int quantity;
  final int? lowStockThreshold;
  final String? photo;
  final String? emoji;
  final String? code;
  final String barcode;
  final bool catalogListed;
  final int? checkoutQuantity;
  final String? createdAt;
  final List<StockBatch> batches;
  final String? lastStockUpdateAt;

  List<StockBatch> get activeBatches {
    final active = batches.where((batch) => batch.quantity > 0).toList();
    if (active.isNotEmpty || quantity < 1) return active;
    return [
      StockBatch(
        id: 'legacy-$id',
        quantity: quantity,
        expiryDate: '',
        receivedAt: createdAt ?? '',
      ),
    ];
  }

  /// Price in pesos; kept for parity with legacy records that only stored `price`.
  double get price => priceCents / 100;
  int get checkoutAvailableQuantity =>
      catalogListed ? (checkoutQuantity ?? quantity) : 0;

  factory Product.fromJson(Map<String, dynamic> json) {
    final cents = json['priceCents'];
    final legacyPrice = json['price'];
    final resolvedCents = cents is num
        ? cents.toInt()
        : legacyPrice is num
        ? (legacyPrice * 100).round()
        : 0;
    return Product(
      id: json['id'] as String? ?? '',
      businessId: json['businessId'] as String? ?? '',
      name: json['name'] as String? ?? '',
      category: json['category'] as String? ?? '',
      store: json['store'] as String? ?? '',
      priceCents: resolvedCents,
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      lowStockThreshold: (json['lowStockThreshold'] as num?)?.toInt(),
      photo: json['photo'] as String?,
      emoji: json['emoji'] as String?,
      code: json['code'] as String?,
      barcode: json['barcode'] as String? ?? '',
      catalogListed: json['catalogListed'] != false,
      checkoutQuantity: (json['checkoutQuantity'] as num?)?.toInt(),
      createdAt: json['createdAt'] as String?,
      batches:
          (json['batches'] as List<dynamic>?)
              ?.map(
                (entry) => StockBatch.fromJson(entry as Map<String, dynamic>),
              )
              .toList() ??
          <StockBatch>[],
      lastStockUpdateAt: json['lastStockUpdateAt'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'businessId': businessId,
    'name': name,
    'category': category,
    'store': store,
    'priceCents': priceCents,
    'quantity': quantity,
    if (lowStockThreshold != null) 'lowStockThreshold': lowStockThreshold,
    if (photo != null) 'photo': photo,
    if (emoji != null) 'emoji': emoji,
    if (code != null) 'code': code,
    'barcode': barcode,
    'catalogListed': catalogListed,
    if (checkoutQuantity != null) 'checkoutQuantity': checkoutQuantity,
    if (createdAt != null) 'createdAt': createdAt,
    'batches': batches.map((batch) => batch.toJson()).toList(),
    if (lastStockUpdateAt != null) 'lastStockUpdateAt': lastStockUpdateAt,
  };

  Product copyWith({
    String? name,
    String? category,
    String? store,
    int? priceCents,
    int? quantity,
    int? lowStockThreshold,
    String? photo,
    String? emoji,
    List<StockBatch>? batches,
    String? lastStockUpdateAt,
    String? barcode,
    bool? catalogListed,
    int? checkoutQuantity,
  }) => Product(
    id: id,
    businessId: businessId,
    name: name ?? this.name,
    category: category ?? this.category,
    store: store ?? this.store,
    priceCents: priceCents ?? this.priceCents,
    quantity: quantity ?? this.quantity,
    lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
    photo: photo ?? this.photo,
    emoji: emoji ?? this.emoji,
    code: code,
    barcode: barcode ?? this.barcode,
    catalogListed: catalogListed ?? this.catalogListed,
    checkoutQuantity: checkoutQuantity ?? this.checkoutQuantity,
    createdAt: createdAt,
    batches: batches ?? this.batches,
    lastStockUpdateAt: lastStockUpdateAt ?? this.lastStockUpdateAt,
  );
}

class StockBatch {
  const StockBatch({
    required this.id,
    required this.quantity,
    required this.expiryDate,
    required this.receivedAt,
  });

  final String id;
  final int quantity;
  final String expiryDate;
  final String receivedAt;

  factory StockBatch.fromJson(Map<String, dynamic> json) => StockBatch(
    id: json['id'] as String? ?? '',
    quantity: (json['quantity'] as num?)?.toInt() ?? 0,
    expiryDate: json['expiryDate'] as String? ?? '',
    receivedAt: json['receivedAt'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'quantity': quantity,
    'expiryDate': expiryDate,
    'receivedAt': receivedAt,
  };
}

class StockMovement {
  StockMovement({
    required this.id,
    required this.businessId,
    required this.itemId,
    required this.direction,
    required this.quantity,
    required this.userId,
    required this.userName,
    required this.role,
    required this.timestamp,
  });

  final String id;
  final String businessId;
  final String itemId;
  final String direction; // IN | OUT
  final int quantity;
  final String userId;
  final String userName;
  final String role;
  final String timestamp;

  factory StockMovement.fromJson(Map<String, dynamic> json) => StockMovement(
    id: json['id'] as String? ?? '',
    businessId: json['businessId'] as String? ?? '',
    itemId: json['itemId'] as String? ?? '',
    direction: json['direction'] as String? ?? 'IN',
    quantity: (json['quantity'] as num?)?.toInt() ?? 0,
    userId: json['userId'] as String? ?? '',
    userName: json['userName'] as String? ?? '',
    role: json['role'] as String? ?? '',
    timestamp: json['timestamp'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'businessId': businessId,
    'itemId': itemId,
    'direction': direction,
    'quantity': quantity,
    'userId': userId,
    'userName': userName,
    'role': role,
    'timestamp': timestamp,
  };
}

class SaleItem {
  SaleItem({
    this.itemId,
    required this.nameSnapshot,
    required this.unitPriceCents,
    required this.qty,
    required this.subtotalCents,
    this.unitPriceSnapshot,
    this.subtotal,
  });

  final String? itemId;
  final String nameSnapshot;
  final int unitPriceCents;
  final int qty;
  final int subtotalCents;
  final double? unitPriceSnapshot;
  final double? subtotal;

  factory SaleItem.fromJson(Map<String, dynamic> json) {
    final unitCents =
        (json['unitPriceCents'] as num?)?.toInt() ??
        ((json['unitPriceSnapshot'] as num?) ?? 0).round() * 100;
    final qty =
        (json['qty'] as num?)?.toInt() ??
        (json['quantity'] as num?)?.toInt() ??
        1;
    final subtotalCents =
        (json['subtotalCents'] as num?)?.toInt() ??
        ((json['subtotal'] as num?) ?? 0).round() * 100;
    return SaleItem(
      itemId: json['itemId'] as String?,
      nameSnapshot: json['nameSnapshot'] as String? ?? '',
      unitPriceCents: unitCents,
      qty: qty,
      subtotalCents: subtotalCents,
      unitPriceSnapshot: (json['unitPriceSnapshot'] as num?)?.toDouble(),
      subtotal: (json['subtotal'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    if (itemId != null) 'itemId': itemId,
    'nameSnapshot': nameSnapshot,
    'unitPriceCents': unitPriceCents,
    'qty': qty,
    'subtotalCents': subtotalCents,
    if (unitPriceSnapshot != null) 'unitPriceSnapshot': unitPriceSnapshot,
    if (subtotal != null) 'subtotal': subtotal,
  };
}

class Sale {
  Sale({
    required this.id,
    required this.businessId,
    required this.userId,
    required this.userName,
    required this.role,
    required this.timestamp,
    required this.items,
    required this.totalCents,
    this.total = 0,
    this.demo = false,
  });

  final String id;
  final String businessId;
  final String userId;
  final String userName;
  final String role;
  final String timestamp;
  final List<SaleItem> items;
  final int totalCents;
  final double total;
  final bool demo;

  factory Sale.fromJson(Map<String, dynamic> json) => Sale(
    id: json['id'] as String? ?? '',
    businessId: json['businessId'] as String? ?? '',
    userId: json['userId'] as String? ?? '',
    userName: json['userName'] as String? ?? '',
    role: json['role'] as String? ?? '',
    timestamp:
        json['timestamp'] as String? ??
        json['date'] as String? ??
        json['createdAt'] as String? ??
        '',
    items:
        (json['items'] as List<dynamic>?)
            ?.map((e) => SaleItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [],
    totalCents:
        (json['totalCents'] as num?)?.toInt() ??
        (((json['total'] as num?) ?? 0) * 100).round(),
    total: (json['total'] as num?)?.toDouble() ?? 0,
    demo: json['demo'] == true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'businessId': businessId,
    'userId': userId,
    'userName': userName,
    'role': role,
    'timestamp': timestamp,
    'items': items.map((e) => e.toJson()).toList(),
    'totalCents': totalCents,
    'total': total,
    if (demo) 'demo': true,
  };
}

class HistoryEntry {
  HistoryEntry({
    required this.id,
    required this.businessId,
    required this.userId,
    required this.userName,
    required this.role,
    required this.action,
    required this.details,
    required this.timestamp,
    this.type,
    this.name,
  });

  final String id;
  final String businessId;
  final String userId;
  final String userName;
  final String role;
  final String action;
  final String details;
  final String timestamp;
  final String? type;
  final String? name;

  /// Resolves legacy records that only stored a `type`.
  String get resolvedAction {
    if (action.isNotEmpty) return action;
    return type == 'added' ? 'STOCK_ADDED' : 'PRODUCT_DELETED';
  }

  String get resolvedDetails =>
      details.isNotEmpty ? details : (name ?? 'Inventory updated');

  String get actor => userName.isNotEmpty ? userName : 'Admin';

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
    id: json['id'] as String? ?? '',
    businessId: json['businessId'] as String? ?? '',
    userId: json['userId'] as String? ?? '',
    userName: json['userName'] as String? ?? json['actor'] as String? ?? '',
    role: json['role'] as String? ?? '',
    action: json['action'] as String? ?? '',
    details: json['details'] as String? ?? '',
    timestamp: json['timestamp'] as String? ?? json['date'] as String? ?? '',
    type: json['type'] as String?,
    name: json['name'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'businessId': businessId,
    'userId': userId,
    'userName': userName,
    'role': role,
    'action': action,
    'details': details,
    'timestamp': timestamp,
    if (type != null) 'type': type,
    if (name != null) 'name': name,
  };
}

class StockRequest {
  StockRequest({
    required this.id,
    required this.businessId,
    required this.userId,
    required this.userName,
    required this.name,
    required this.type,
    required this.product,
    this.quantity = 1,
    this.status = 'pending',
    this.resolvedAt,
    required this.date,
  });

  final String id;
  final String businessId;
  final String userId;
  final String userName;
  final String name;
  final String type;
  final String product;
  final int quantity;
  String status;
  String? resolvedAt;
  final String date;

  factory StockRequest.fromJson(Map<String, dynamic> json) => StockRequest(
    id: json['id'] as String? ?? '',
    businessId: json['businessId'] as String? ?? '',
    userId: json['userId'] as String? ?? '',
    userName: json['userName'] as String? ?? '',
    name: json['name'] as String? ?? json['userName'] as String? ?? '',
    type: json['type'] as String? ?? '',
    product: json['product'] as String? ?? json['details'] as String? ?? '',
    quantity: (json['quantity'] as num?)?.toInt() ?? 1,
    status: json['status'] as String? ?? 'pending',
    resolvedAt: json['resolvedAt'] as String?,
    date: json['date'] as String? ?? json['timestamp'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'businessId': businessId,
    'userId': userId,
    'userName': userName,
    'name': name,
    'type': type,
    'product': product,
    'quantity': quantity,
    'status': status,
    if (resolvedAt != null) 'resolvedAt': resolvedAt,
    'date': date,
  };
}

class Business {
  Business({
    required this.id,
    required this.name,
    required this.createdAt,
    this.accent = '',
    List<Category>? categories,
    List<Product>? items,
    List<Sale>? sales,
    List<StockMovement>? stockMovements,
    List<HistoryEntry>? history,
    List<StockRequest>? requests,
    BusinessPreferences? preferences,
  }) : categories = categories ?? <Category>[],
       items = items ?? <Product>[],
       sales = sales ?? <Sale>[],
       stockMovements = stockMovements ?? <StockMovement>[],
       history = history ?? <HistoryEntry>[],
       requests = requests ?? <StockRequest>[],
       preferences = preferences ?? const BusinessPreferences();

  final String id;
  String name;
  final String createdAt;
  final String accent;
  List<Category> categories;
  List<Product> items;
  List<Sale> sales;
  List<StockMovement> stockMovements;
  List<HistoryEntry> history;
  List<StockRequest> requests;
  BusinessPreferences preferences;

  factory Business.fromJson(Map<String, dynamic> json) => Business(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
    accent: json['accent'] as String? ?? '',
    categories:
        (json['categories'] as List<dynamic>?)
            ?.map((e) => Category.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <Category>[],
    items:
        (json['items'] as List<dynamic>?)
            ?.map((e) => Product.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <Product>[],
    sales:
        (json['sales'] as List<dynamic>?)
            ?.map((e) => Sale.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <Sale>[],
    stockMovements:
        (json['stockMovements'] as List<dynamic>?)
            ?.map((e) => StockMovement.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <StockMovement>[],
    history:
        (json['history'] as List<dynamic>?)
            ?.map((e) => HistoryEntry.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <HistoryEntry>[],
    requests:
        (json['requests'] as List<dynamic>?)
            ?.map((e) => StockRequest.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <StockRequest>[],
    preferences: BusinessPreferences.fromJson(
      (json['preferences'] as Map<String, dynamic>?) ?? const {},
    ),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt,
    'accent': accent,
    'categories': categories.map((e) => e.toJson()).toList(),
    'items': items.map((e) => e.toJson()).toList(),
    'sales': sales.map((e) => e.toJson()).toList(),
    'stockMovements': stockMovements.map((e) => e.toJson()).toList(),
    'history': history.map((e) => e.toJson()).toList(),
    'requests': requests.map((e) => e.toJson()).toList(),
    'preferences': preferences.toJson(),
  };
}

class User {
  User({
    required this.id,
    required this.username,
    required this.name,
    required this.email,
    this.password = '',
    required this.role,
    this.active = true,
    List<String>? businessIds,
  }) : businessIds = businessIds ?? <String>[];

  final String id;
  final String username;
  final String name;
  final String email;
  String password;
  final String role;
  bool active;
  List<String> businessIds;

  bool get isAdmin => role == 'Admin';

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as String? ?? '',
    username: json['username'] as String? ?? '',
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    password: json['password'] as String? ?? '',
    role: json['role'] as String? ?? 'Staff',
    active: json['active'] != false,
    businessIds:
        (json['businessIds'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        <String>[],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'name': name,
    'email': email,
    'password': password,
    'role': role,
    'active': active,
    'businessIds': businessIds,
  };
}

class Profile {
  const Profile({this.name = 'Admin Name', this.email = '', this.photo = ''});

  final String name;
  final String email;
  final String photo;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    name: json['name'] as String? ?? 'Admin Name',
    email: json['email'] as String? ?? '',
    photo: json['photo'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'photo': photo,
  };
}

class Session {
  const Session({required this.userId, required this.createdAt});

  final String userId;
  final String createdAt;

  factory Session.fromJson(Map<String, dynamic> json) => Session(
    userId: json['userId'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {'userId': userId, 'createdAt': createdAt};
}

/// Root persisted document, `version` matches the web app's schema version.
class AppData {
  AppData({
    this.version = 2,
    Map<String, Business>? businesses,
    List<User>? users,
    Profile? profile,
  }) : businesses = businesses ?? <String, Business>{},
       users = users ?? <User>[],
       profile = profile ?? const Profile();

  final int version;
  Map<String, Business> businesses;
  List<User> users;
  Profile profile;

  factory AppData.fromJson(Map<String, dynamic> json) => AppData(
    version: (json['version'] as num?)?.toInt() ?? 2,
    businesses: ((json['businesses'] as Map<String, dynamic>?) ?? const {}).map(
      (key, value) =>
          MapEntry(key, Business.fromJson(value as Map<String, dynamic>)),
    ),
    users:
        (json['users'] as List<dynamic>?)
            ?.map((e) => User.fromJson(e as Map<String, dynamic>))
            .toList() ??
        <User>[],
    profile: Profile.fromJson(
      (json['profile'] as Map<String, dynamic>?) ?? const {},
    ),
  );

  Map<String, dynamic> toJson() => {
    'version': version,
    'businesses': businesses.map((key, value) => MapEntry(key, value.toJson())),
    'users': users.map((e) => e.toJson()).toList(),
    'profile': profile.toJson(),
  };
}
