import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../models/models.dart';

/// Central session + data store for the whole app.
///
/// Replaces the browser `localStorage` layer from `app.js`: the server is now
/// the source of truth, and this class only keeps the signed-in user, the
/// active business, and the caches each screen renders from.
class AppState extends ChangeNotifier {
  AppState(this.api);

  final ApiClient api;

  static const _tokenKey = 'inventory_token';

  static const seedCategories = <String>[
    'Food',
    'Drinks',
    'Grocery',
    'Household',
    'Personal care',
    'Other',
  ];

  AppUser? user;
  Profile profile = const Profile(name: 'Admin Name', email: '', photo: '');
  String? activeBusinessId;
  List<BusinessRef> businesses = const <BusinessRef>[];
  List<Product> products = const <Product>[];
  List<String> categories = seedCategories;
  Preferences preferences = const Preferences(
    compactCards: false,
    lowStockThreshold: 5,
  );

  // --------------------------------------------------- server-backed extras
  List<AppUser> accounts = const <AppUser>[];
  List<StaffRequest> requests = const <StaffRequest>[];
  List<HistoryEntry> history = const <HistoryEntry>[];
  int historyTotal = 0;
  bool historyHasMore = false;
  List<String> historyFilterUsers = const <String>[];
  List<String> historyFilterActions = const <String>[];
  SalesReport? report;
  BestDayReport? bestDay;

  bool bootstrapped = false;
  bool busy = false;

  String _toast = '';
  int _toastSeq = 0;

  String get toastMessage => _toast;
  int get toastSequence => _toastSeq;

  bool get signedIn => user != null;
  bool get isAdmin => user?.isAdmin ?? false;

  BusinessRef? get activeBusiness {
    final id = activeBusinessId;
    if (id == null) return null;
    for (final business in businesses) {
      if (business.id == id) return business;
    }
    return businesses.isEmpty ? null : businesses.first;
  }

  /// Shows the floating toast used by `notify()` in the original.
  void notify(String message) {
    _toast = message;
    _toastSeq++;
    notifyListeners();
  }

  // ------------------------------------------------------------- session

  /// Restores a previous session, mirroring `getCurrentUser()` at boot.
  Future<bool> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      bootstrapped = true;
      return false;
    }
    api.token = token;
    final result = await api.get('/api/auth/me');
    if (!result.isOk || result.value is! Map) {
      api.token = null;
      await prefs.remove(_tokenKey);
      bootstrapped = true;
      return false;
    }
    _applyMe(Map<String, dynamic>.from(result.value as Map));
    await _loadWorkspace();
    bootstrapped = true;
    return true;
  }

  /// `loginRole` is `'Admin'` or `'Staff'`, matching the two login modes.
  Future<String?> login({
    required String username,
    required String password,
    required String loginRole,
  }) async {
    final result = await api.post('/api/auth/login', {
      'username': username,
      'password': password,
      'loginRole': loginRole,
    });
    if (!result.isOk) return result.error;
    final payload = result.value as Map;
    final token = '${payload['token']}';
    api.token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);

    user = AppUser.fromJson(
      Map<String, dynamic>.from(payload['user'] as Map),
    );
    activeBusinessId = '${payload['activeBusinessId']}';
    await _loadWorkspace();
    notifyListeners();
    return null;
  }

  Future<void> logout() async {
    await api.post('/api/auth/logout');
    api.token = null;
    user = null;
    activeBusinessId = null;
    businesses = const <BusinessRef>[];
    products = const <Product>[];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    notifyListeners();
  }

  void _applyMe(Map<String, dynamic> payload) {
    user = AppUser.fromJson(
      Map<String, dynamic>.from(payload['user'] as Map),
    );
    profile = Profile.fromJson(
      Map<String, dynamic>.from(payload['profile'] as Map),
    );
    activeBusinessId = '${payload['activeBusinessId']}';
    businesses = ((payload['businesses'] as List?) ?? const [])
        .map((e) => BusinessRef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Loads everything a signed-in user needs before the first frame of the
  /// shell: products, categories and preferences for the active business.
  Future<void> _loadWorkspace() async {
    await Future.wait([
      refreshProducts(),
      _loadCategories(),
      _loadPreferences(),
    ]);
  }

  Future<String?> _loadCategories() async {
    final result = await api.get('/api/categories');
    if (!result.isOk || result.value is! Map) return result.error;
    final list = ((result.value as Map)['categories'] as List?)
        ?.map((e) => '$e')
        .toList();
    if (list != null && list.isNotEmpty) categories = list;
    return null;
  }

  Future<String?> _loadPreferences() async {
    final result = await api.get('/api/preferences');
    if (!result.isOk || result.value is! Map) return null;
    preferences = Preferences.fromJson(
      Map<String, dynamic>.from((result.value as Map)['preferences'] as Map),
    );
    return null;
  }

  // -------------------------------------------------------- business

  Future<String?> switchBusiness(String businessId) async {
    final result = await api.post('/api/session/business', {
      'businessId': businessId,
    });
    if (!result.isOk) return result.error;
    activeBusinessId = businessId;
    await _loadWorkspace();
    notifyListeners();
    return null;
  }

  // ------------------------------------------------------------ products

  Future<String?> refreshProducts() async {
    final result = await api.get('/api/products');
    if (!result.isOk) return result.error;
    if (result.value is Map) {
      products = ((result.value as Map)['products'] as List?)
              ?.map((e) => Product.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          const <Product>[];
      notifyListeners();
    }
    return null;
  }

  /// Creates a product; returns the server error or null on success.
  Future<String?> createProduct({
    required String name,
    required String category,
    required double price,
    required int quantity,
    required String store,
    String emoji = '',
    String photo = '',
    String barcode = '',
    String expiryDate = '',
  }) async {
    final result = await api.post('/api/products', {
      'name': name,
      'category': category,
      'price': price,
      'quantity': quantity,
      'store': store,
      'emoji': emoji,
      'photo': photo,
      'barcode': barcode,
      'expiryDate': expiryDate,
    });
    if (!result.isOk) return result.error;
    await refreshProducts();
    await _loadCategories();
    return null;
  }

  Future<String?> editProduct({
    required String id,
    required String name,
    required String category,
    required double price,
    String store = '',
    String emoji = '',
    String photo = '',
    String barcode = '',
  }) async {
    final body = <String, dynamic>{
      'name': name,
      'category': category,
      'price': price,
      'store': store,
      'emoji': emoji,
      'photo': photo,
      'barcode': barcode,
    };
    final result = await api.patch('/api/products/$id', body);
    if (!result.isOk) return result.error;
    await refreshProducts();
    await _loadCategories();
    return null;
  }

  Future<String?> publishProduct(String id) async {
    final result = await api.post('/api/products/$id/catalog', const {});
    if (!result.isOk) return result.error;
    await refreshProducts();
    return null;
  }

  Future<String?> removeProducts(List<String> ids) async {
    if (ids.isEmpty) return null;
    final result = await api.post('/api/products/remove', {'ids': ids});
    if (!result.isOk) return result.error;
    await refreshProducts();
    return null;
  }

  /// `direction` is `'IN'` (restock) or `'OUT'` (deduct / QR checkout).
  Future<String?> adjustStock({
    required String productId,
    required int quantity,
    String direction = 'IN',
    String expiryDate = '',
  }) async {
    final result = await api.post(
      '/api/products/$productId/stock-movements',
      {'quantity': quantity, 'direction': direction, 'expiryDate': expiryDate},
    );
    if (!result.isOk) return result.error;
    await refreshProducts();
    return null;
  }

  // -------------------------------------------------------------- sales

  Future<String?> completeCheckout(Map<String, int> cart) async {
    final lines = [
      for (final entry in cart.entries)
        {'id': entry.key, 'quantity': entry.value},
    ];
    final result = await api.post('/api/sales', {'lines': lines});
    if (!result.isOk) return result.error;
    await refreshProducts();
    return null;
  }

  // ----------------------------------------------------------- requests

  Future<String?> submitRequest({required String type, required String details}) async {
    final result = await api.post('/api/requests', {
      'type': type,
      'details': details,
    });
    return result.isOk ? null : result.error;
  }

  // ------------------------------------------------------------ profile

  Future<String?> saveProfile(Profile next) async {
    final result = await api.patch('/api/profile', next.toJson());
    if (!result.isOk) return result.error;
    profile = next;
    notifyListeners();
    return null;
  }

  Future<String?> savePreferences(Preferences next) async {
    final result = await api.patch('/api/preferences', {
      'compactCards': next.compactCards,
      'lowStockThreshold': next.lowStockThreshold,
    });
    if (!result.isOk) return result.error;
    preferences = next;
    notifyListeners();
    return null;
  }

  // ------------------------------------------------------------------ panel
  // Staff account management (admin panel).

  Future<String?> loadAccounts() async {
    final result = await api.get('/api/users');
    if (!result.isOk || result.value is! Map) return result.error;
    accounts = [
      for (final e in _listOf(result.value))
        AppUser.fromJson(Map<String, dynamic>.from(e)),
    ];
    notifyListeners();
    return null;
  }

  Future<String?> createAccount({
    required String username,
    required String name,
    required String email,
    required String password,
    required String role,
    required List<String> businessIds,
  }) async {
    final result = await api.post('/api/users', {
      'username': username,
      'name': name,
      'email': email,
      'password': password,
      'role': role,
      'businessIds': businessIds,
    });
    if (!result.isOk) return result.error;
    await loadAccounts();
    return null;
  }

  Future<String?> setAccountActive({
    required String id,
    required bool active,
  }) async {
    final result = await api.patch('/api/users/$id', {'active': active});
    if (!result.isOk) return result.error;
    await loadAccounts();
    return null;
  }

  Future<String?> resetAccountPassword({
    required String id,
    required String password,
  }) async {
    final result = await api.post('/api/users/$id/password-reset', {
      'password': password,
    });
    if (!result.isOk) return result.error;
    notifyListeners();
    return null;
  }

  // ---------------------------------------------------------------- requests

  Future<String?> loadRequests() async {
    final result = await api.get('/api/requests');
    if (!result.isOk || result.value is! Map) return result.error;
    requests = [
      for (final e in _listOf(result.value))
        StaffRequest.fromJson(Map<String, dynamic>.from(e)),
    ];
    notifyListeners();
    return null;
  }

  Future<String?> resolveRequest({
    required String id,
    required String status,
  }) async {
    final result = await api.patch('/api/requests/$id', {'status': status});
    if (!result.isOk) return result.error;
    await loadRequests();
    return null;
  }

  // ------------------------------------------------------------------ history

  Future<String?> loadHistory({
    String search = '',
    String user = '',
    String action = '',
    String from = '',
    String to = '',
    int limit = 25,
  }) async {
    final query = <String, String>{'limit': '$limit'};
    if (search.isNotEmpty) query['search'] = search;
    if (user.isNotEmpty) query['user'] = user;
    if (action.isNotEmpty) query['action'] = action;
    if (from.isNotEmpty) query['from'] = from;
    if (to.isNotEmpty) query['to'] = to;
    final result = await api.get('/api/history', query: query);
    if (!result.isOk || result.value is! Map) return result.error;
    final map = result.value as Map;
    history = [
      for (final e in _listOf(map['entries']))
        HistoryEntry.fromJson(Map<String, dynamic>.from(e)),
    ];
    historyTotal = (map['total'] as num?)?.toInt() ?? 0;
    historyHasMore = map['hasMore'] == true;
    final filters = map['filters'] is Map ? map['filters'] as Map : const {};
    historyFilterUsers = [
      for (final e in _listOf(filters['users'])) '$e',
    ];
    historyFilterActions = [
      for (final e in _listOf(filters['actions'])) '$e',
    ];
    notifyListeners();
    return null;
  }

  // ------------------------------------------------------------------ reports

  Future<String?> loadReports({String period = 'week', int offset = 0}) async {
    final result = await api.get('/api/reports', query: {
      'period': period,
      'offset': '$offset',
    });
    if (!result.isOk || result.value is! Map) return result.error;
    report = SalesReport.fromJson(Map<String, dynamic>.from(result.value as Map));
    notifyListeners();
    return null;
  }

  Future<String?> loadBestDay({String range = '30'}) async {
    final result = await api.get('/api/reports/best-day', query: {
      'range': range,
    });
    if (!result.isOk || result.value is! Map) return result.error;
    bestDay = BestDayReport.fromJson(Map<String, dynamic>.from(result.value as Map));
    notifyListeners();
    return null;
  }

  // ------------------------------------------------------------------ panel

  Future<String?> createBusiness({required String name, String accent = ''}) async {
    final result = await api.post('/api/businesses', {
      'name': name,
      'accent': accent,
    });
    if (!result.isOk) return result.error;
    final business = ((result.value as Map)['business'] as Map?) ??
        const <String, dynamic>{};
    if (business.containsKey('id') &&
        businesses.every((b) => b.id != business['id'])) {
      businesses = [
        ...businesses,
        BusinessRef.fromJson(Map<String, dynamic>.from(business)),
      ];
    }
    notifyListeners();
    return null;
  }

  Future<String?> renameBusiness(
    String businessId, {
    required String name,
  }) async {
    final result = await api.patch('/api/businesses/$businessId', {'name': name});
    if (!result.isOk) return result.error;
    notifyListeners();
    return null;
  }

  Future<String?> resetDemoData() async {
    final result = await api.post('/api/admin/reset-demo');
    if (!result.isOk) return result.error;
    notifyListeners();
    return null;
  }

  static List<dynamic> _listOf(dynamic value) =>
      (value as List?)?.toList() ?? const <dynamic>[];
}
