import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'repository.dart';

/// HTTP implementation of [InventoryRepository].
///
/// This is the "real backend" seam described in `README.md`: every method maps
/// to one of the suggested endpoints, so swapping `LocalRepository` for this
/// class (see `bootstrap()` in `app.dart`) moves the app onto a server without
/// touching a single screen.
///
/// The server is expected to expose the endpoints below:
///
/// | Method | Endpoint |
/// | --- | --- |
/// | login / logout / me | `POST /api/auth/login`, `POST /api/auth/logout`, `GET /api/auth/me` |
/// | accounts | `GET/POST /api/users`, `PATCH /api/users/{id}` |
/// | products | `GET/POST /api/businesses/{id}/products`, `PATCH/DELETE /api/products/{id}` |
/// | stock | `POST /api/products/{id}/stock-movements` |
/// | sales | `POST /api/businesses/{id}/sales` |
/// | history / reports / requests | `GET /api/businesses/{id}/history`, `/reports`, `/requests` |
/// | businesses | `GET/POST /api/businesses`, `PATCH /api/businesses/{id}` |
///
/// Authentication uses a bearer token issued by `/api/auth/login`.
class ApiRepository implements InventoryRepository {
  ApiRepository({required this.baseUrl, http.Client? client})
    : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  String? _token;
  AppData _data = AppData();
  User? _currentUser;
  String _activeBusinessId = 'townmart';

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  // ------------------------------------------------------------- transport

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _client.post(
      _uri(path),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> _patch(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _client.patch(
      _uri(path),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final response = await _client.get(_uri(path), headers: _headers);
    return _decode(response);
  }

  Future<void> _delete(String path) async {
    final response = await _client.delete(_uri(path), headers: _headers);
    _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    final body = response.body.isEmpty
        ? <String, dynamic>{}
        : (jsonDecode(response.body) as Map<String, dynamic>);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message =
          body['error']?.toString() ??
          body['message']?.toString() ??
          'Request failed (${response.statusCode})';
      throw InventoryException(message);
    }
    return body;
  }

  // -------------------------------------------------------------- lifecycle

  @override
  Future<void> initialize() async {
    await _refreshAll();
  }

  Future<void> _refreshAll() async {
    try {
      final me = await _get('/api/auth/me');
      _token ??= me['token'] as String?;
      final userJson = me['user'] as Map<String, dynamic>?;
      if (userJson != null) _currentUser = User.fromJson(userJson);
    } catch (_) {
      _currentUser = null;
    }
    await _refreshBusinesses();
    await _refreshAccounts();
    if (_currentUser != null) await _refreshActiveBusinessData();
  }

  Future<void> _refreshBusinesses() async {
    final body = await _get('/api/businesses');
    final list = (body['businesses'] as List<dynamic>?) ?? const [];
    _data.businesses = {
      for (final entry in list)
        (entry as Map<String, dynamic>)['id'] as String: Business.fromJson(
          entry,
        ),
    };
  }

  Future<void> _refreshAccounts() async {
    final body = await _get('/api/users');
    final list = (body['users'] as List<dynamic>?) ?? const [];
    _data.users = [
      for (final entry in list) User.fromJson(entry as Map<String, dynamic>),
    ];
  }

  Future<void> _refreshActiveBusinessData() async {
    final id = _activeBusinessId;
    if (!_data.businesses.containsKey(id)) return;
    final body = await _get('/api/businesses/$id');
    final updated = Business.fromJson(
      (body['business'] as Map<String, dynamic>?) ??
          (body as Map<String, dynamic>),
    );
    _data.businesses[id] = updated;
  }

  // ---------------------------------------------------------------- session

  @override
  User? get currentUser => _currentUser;

  @override
  String get activeBusinessId => _activeBusinessId;

  @override
  Future<User> login({
    required String username,
    required String password,
    required String role,
  }) async {
    final body = await _post('/api/auth/login', {
      'username': username,
      'password': password,
      'role': role,
    });
    _token = body['token'] as String?;
    final user = User.fromJson(body['user'] as Map<String, dynamic>);
    _currentUser = user;
    _activeBusinessId = user.businessIds.isNotEmpty
        ? user.businessIds.first
        : 'townmart';
    await _refreshAll();
    return user;
  }

  @override
  Future<void> logout() async {
    try {
      await _post('/api/auth/logout', const {});
    } catch (_) {
      // Clearing the local session must never fail.
    }
    _token = null;
    _currentUser = null;
  }

  @override
  Future<void> setActiveBusiness(String businessId) async {
    _activeBusinessId = businessId;
    await _refreshActiveBusinessData();
  }

  // ------------------------------------------------------------------ reads

  @override
  AppData get data => _data;

  @override
  List<Business> businesses() =>
      _data.businesses.values.toList(growable: false);

  @override
  Business activeBusiness() {
    return _data.businesses[_activeBusinessId] ??
        _data.businesses['townmart'] ??
        _data.businesses.values.first;
  }

  @override
  List<Product> products(String businessId) =>
      _data.businesses[businessId]?.items ?? const <Product>[];

  @override
  List<HistoryEntry> history(String businessId) =>
      _data.businesses[businessId]?.history ?? const <HistoryEntry>[];

  @override
  List<Sale> sales(String businessId) =>
      _data.businesses[businessId]?.sales ?? const <Sale>[];

  @override
  List<StockRequest> requests(String businessId) =>
      _data.businesses[businessId]?.requests ?? const <StockRequest>[];

  @override
  List<User> accounts() =>
      _data.users.where((user) => user.role != 'Admin').toList(growable: false);

  @override
  Profile profile() => _data.profile;

  @override
  BusinessPreferences preferences(String businessId) =>
      _data.businesses[businessId]?.preferences ?? const BusinessPreferences();

  // --------------------------------------------------------------- products

  @override
  Future<Product> addProduct(ProductInput input) async {
    final body = await _post('/api/businesses/$_activeBusinessId/products', {
      'name': input.name,
      'category': input.category,
      'store': input.store,
      'quantity': input.quantity,
      'price': input.price,
      'photo': input.photo,
      'emoji': input.emoji,
      'barcode': input.barcode,
      'expiryDate': input.expiryDate,
    });
    await _refreshActiveBusinessData();
    return Product.fromJson(body['product'] as Map<String, dynamic>);
  }

  @override
  Future<Product> editProduct(String productId, ProductInput input) async {
    final body = await _patch('/api/products/$productId', {
      'name': input.name,
      'category': input.category,
      'store': input.store,
      'quantity': input.quantity,
      'price': input.price,
      'photo': input.photo,
      'emoji': input.emoji,
      'barcode': input.barcode,
    });
    await _refreshActiveBusinessData();
    return Product.fromJson(body['product'] as Map<String, dynamic>);
  }

  @override
  Future<void> addStock(
    String productId,
    int quantity,
    String expiryDate,
  ) async {
    await _post('/api/products/$productId/stock-movements', {
      'quantity': quantity,
      'direction': 'IN',
      'expiryDate': expiryDate,
    });
    await _refreshActiveBusinessData();
  }

  @override
  Future<void> adjustStock(
    String productId,
    int quantity,
    String direction,
  ) async {
    await _post('/api/products/$productId/stock-movements', {
      'quantity': quantity,
      'direction': direction,
    });
    await _refreshActiveBusinessData();
  }

  @override
  Future<void> moveCatalogStock(
    String productId,
    int quantity,
    String direction,
  ) async {
    await _post('/api/products/$productId/catalog-movements', {
      'quantity': quantity,
      'direction': direction,
    });
    await _refreshActiveBusinessData();
  }

  @override
  Future<void> removeProducts(List<String> productIds) async {
    for (final id in productIds) {
      await _delete('/api/products/$id');
    }
    await _refreshActiveBusinessData();
  }

  // ------------------------------------------------------------------ sales

  @override
  Future<Sale> createSale(List<CartLine> lines) async {
    final body = await _post('/api/businesses/$_activeBusinessId/sales', {
      'items': [
        for (final line in lines) {'itemId': line.id, 'qty': line.quantity},
      ],
    });
    await _refreshActiveBusinessData();
    return Sale.fromJson(body['sale'] as Map<String, dynamic>);
  }

  // ------------------------------------------------------------- businesses

  @override
  Future<Business> createBusiness(String name, String accent) async {
    final body = await _post('/api/businesses', {
      'name': name,
      'accent': accent,
    });
    await _refreshBusinesses();
    return Business.fromJson(body['business'] as Map<String, dynamic>);
  }

  @override
  Future<void> renameBusiness(String businessId, String name) async {
    await _patch('/api/businesses/$businessId', {'name': name});
    await _refreshBusinesses();
  }

  // --------------------------------------------------------------- accounts

  @override
  Future<User> createStaffAccount(AccountInput input) async {
    final body = await _post('/api/users', {
      'name': input.name,
      'username': input.username,
      'email': input.email,
      'password': input.password,
      'role': input.role,
      'businessIds': input.businessIds,
    });
    await _refreshAccounts();
    return User.fromJson(body['user'] as Map<String, dynamic>);
  }

  @override
  Future<void> setAccountActive(String accountId, bool active) async {
    await _patch('/api/users/$accountId', {'active': active});
    await _refreshAccounts();
  }

  @override
  Future<void> resetStaffPassword(String accountId, String password) async {
    await _post('/api/users/$accountId/password-reset', {'password': password});
    await _refreshAccounts();
  }

  // --------------------------------------------------------------- requests

  @override
  Future<StockRequest> submitRequest(StockRequestInput input) async {
    final body = await _post('/api/businesses/$_activeBusinessId/requests', {
      'type': input.type,
      'details': input.details,
    });
    await _refreshActiveBusinessData();
    return StockRequest.fromJson(body['request'] as Map<String, dynamic>);
  }

  @override
  Future<void> resolveRequest(String requestId, String status) async {
    await _patch('/api/requests/$requestId', {'status': status});
    await _refreshActiveBusinessData();
  }

  // ------------------------------------------------------ profile/settings

  @override
  Future<void> saveProfile(Profile profile) async {
    await _patch('/api/me', profile.toJson());
    _data.profile = profile;
  }

  @override
  Future<void> savePreferences(
    String businessId,
    BusinessPreferences prefs,
  ) async {
    await _patch('/api/businesses/$businessId/preferences', prefs.toJson());
    final business = _data.businesses[businessId];
    if (business != null) business.preferences = prefs;
  }

  // ------------------------------------------------------------------ reset

  @override
  Future<void> resetDemoData() async {
    await _post('/api/demo/reset', const {});
    await _refreshAll();
  }

  /// Releases the underlying HTTP client.
  void dispose() => _client.close();
}
