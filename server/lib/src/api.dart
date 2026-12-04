import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'passwords.dart';
import 'permissions.dart';
import 'reports.dart';
import 'seed.dart';
import 'store.dart';
import 'util.dart';

/// Every HTTP endpoint the Flutter client talks to.
///
/// Business scoping is resolved from the signed-in session rather than from
/// anything the caller sends, so a client can never read or write another
/// business's data by editing a URL.
class Api {
  Api(
    this.store, {
    this.ownerAccessCode = '',
    this.ownerSessionTtl = const Duration(minutes: 30),
  });

  final Store store;

  /// Owner access code for the separate admin-account console. Supplied by the
  /// server process (the `OWNER_ACCESS_CODE` environment variable), never by
  /// the client. When empty, owner endpoints are disabled.
  final String ownerAccessCode;

  /// How long an unlocked owner console stays valid.
  final Duration ownerSessionTtl;

  int _ownerFailures = 0;
  DateTime? _ownerLockedUntil;

  Router buildRouter() {
    final router = Router();

    router.get(
      '/',
      (Request r) => _ok({'service': 'inventory-api', 'version': 1}),
    );

    // Auth / session -----------------------------------------------------
    router.post('/api/auth/login', _login);
    router.post('/api/auth/logout', _logout);
    router.get('/api/auth/me', _me);
    router.post('/api/session/business', _switchBusiness);

    // Businesses ---------------------------------------------------------
    router.get('/api/businesses', _listBusinesses);
    router.post('/api/businesses', _createBusiness);
    router.patch('/api/businesses/<id>', _renameBusiness);

    // Preferences / categories -------------------------------------------
    router.get('/api/preferences', _getPreferences);
    router.patch('/api/preferences', _patchPreferences);
    router.get('/api/categories', _getCategories);

    // Products -----------------------------------------------------------
    router.get('/api/products', _listProducts);
    router.post('/api/products', _createProduct);
    router.post('/api/products/remove', _removeProducts);
    router.patch('/api/products/<id>', _editProduct);
    router.post('/api/products/<id>/catalog', _publishProduct);
    router.post('/api/products/<id>/catalog-movements', _catalogMovement);
    router.delete('/api/products/<id>', _deleteProduct);
    router.post('/api/products/<id>/stock-movements', _stockMovement);

    // Sales --------------------------------------------------------------
    router.get('/api/sales', _listSales);
    router.post('/api/sales', _createSale);

    // History ------------------------------------------------------------
    router.get('/api/history', _history);

    // Requests -----------------------------------------------------------
    router.get('/api/requests', _listRequests);
    router.post('/api/requests', _createRequest);
    router.patch('/api/requests/<id>', _resolveRequest);

    // Accounts -----------------------------------------------------------
    router.get('/api/users', _listUsers);
    router.post('/api/users', _createUser);
    router.patch('/api/users/<id>', _setUserActive);
    router.post('/api/users/<id>/password-reset', _resetPassword);

    // Owner console (Admin account management, server-enforced) ----------
    router.post('/api/owner/login', _ownerLogin);
    router.post('/api/owner/logout', _ownerLogout);
    router.get('/api/owner/me', _ownerMe);
    router.get('/api/owner/admins', _ownerListAdmins);
    router.post('/api/owner/admins', _ownerCreateAdmin);
    router.patch('/api/owner/admins/<id>', _ownerSetAdminActive);
    router.post('/api/owner/admins/<id>/password-reset', _ownerResetPassword);

    // Profile ------------------------------------------------------------
    router.get('/api/profile', _getProfile);
    router.patch('/api/profile', _patchProfile);

    // Reports ------------------------------------------------------------
    router.get('/api/reports', _reports);
    router.get('/api/reports/best-day', _bestDay);

    // Maintenance --------------------------------------------------------
    router.post('/api/admin/reset-demo', _resetDemo);

    return router;
  }

  // ---------------------------------------------------------------- helpers

  Response _ok(Object? body, {int status = 200}) => Response(
    status,
    body: jsonEncode(body),
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );

  Response _err(String message, {int status = 400}) =>
      _ok({'error': message}, status: status);

  Future<Map<String, dynamic>> _body(Request request) async {
    final raw = await request.readAsString();
    if (raw.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      /* fall through: validation below reports the useful message */
    }
    return <String, dynamic>{};
  }

  String _bearer(Request request) {
    final header = request.headers['authorization'] ?? '';
    return header.toLowerCase().startsWith('bearer ')
        ? header.substring(7).trim()
        : header.trim();
  }

  _Auth? _auth(Request request) {
    final token = _bearer(request);
    if (token.isEmpty) return null;
    final session = store.session(token);
    if (session == null) return null;
    final user = store.user('${session['userId']}');
    if (user == null || user['active'] == false) return null;
    final businessIds =
        (user['businessIds'] as List?)?.cast<String>().toList() ?? <String>[];
    if (businessIds.isEmpty) return null;
    var active = '${session['activeBusinessId']}';
    if (!businessIds.contains(active)) {
      active = businessIds.first;
      session['activeBusinessId'] = active;
      store.put(store.sessions, token, session);
    }
    return _Auth(
      token: token,
      session: session,
      user: user,
      businessId: active,
    );
  }

  /// Authenticated context for this request, or null when there is no valid
  /// session. Handlers respond with 401 when this returns null.
  _Auth? _require(Request request) => _auth(request);

  bool _isAdmin(_Auth auth) => auth.user['role'] == 'Admin';

  /// Returns the owner-console session for this request, or null. Only tokens
  /// issued by `/api/owner/login` are accepted here; regular Admin tokens are
  /// deliberately rejected.
  _OwnerAuth? _ownerAuth(Request request) {
    final token = _bearer(request);
    if (token.isEmpty) return null;
    final session = store.ownerSession(token);
    if (session == null) return null;
    final expires = parseInstant('${session['expiresAt']}');
    if (expires == null || expires.isBefore(DateTime.now().toUtc())) {
      store.remove(store.ownerSessions, token);
      return null;
    }
    return _OwnerAuth(token: token);
  }

  void _logOwner(String action, String details, String businessId) {
    if (businessId.isEmpty) return;
    store.appendHistory(
      businessId: businessId,
      userId: 'owner',
      userName: 'Owner',
      role: 'Owner',
      action: action,
      details: details,
    );
  }

  String _firstBusinessId() {
    final all = store.all(store.businesses);
    return all.isEmpty ? '' : '${all.first['id'] ?? ''}';
  }

  void _log(_Auth auth, String action, String details, {String? businessId}) {
    store.appendHistory(
      businessId: businessId ?? auth.businessId,
      userId: '${auth.user['id']}',
      userName: '${auth.user['name'] ?? auth.user['username']}',
      role: '${auth.user['role']}',
      action: action,
      details: details,
    );
  }

  Map<String, dynamic> _publicUser(Map<String, dynamic> user) => {
    'id': user['id'],
    'username': user['username'],
    'name': user['name'],
    'email': user['email'],
    'role': user['role'],
    'active': user['active'],
    'businessIds': user['businessIds'],
  };

  List<Map<String, dynamic>> _visibleBusinesses(_Auth auth) {
    final all = store.all(store.businesses);
    final scoped = _isAdmin(auth)
        ? all
        : all
              .where(
                (b) => (auth.user['businessIds'] as List).contains(b['id']),
              )
              .toList();
    scoped.sort((a, b) {
      final leftOrder = (a['sortOrder'] as num?)?.toInt() ?? 1 << 30;
      final rightOrder = (b['sortOrder'] as num?)?.toInt() ?? 1 << 30;
      if (leftOrder != rightOrder) return leftOrder.compareTo(rightOrder);
      final left = '${a['createdAt'] ?? ''}';
      final right = '${b['createdAt'] ?? ''}';
      final byDate = left.compareTo(right);
      if (byDate != 0) return byDate;
      return '${a['name']}'.compareTo('${b['name']}');
    });
    return scoped;
  }

  // ------------------------------------------------------------------- auth

  Future<Response> _login(Request request) async {
    final body = await _body(request);
    final username = '${body['username'] ?? ''}'.trim();
    final password = '${body['password'] ?? ''}';
    final loginRole = '${body['loginRole'] ?? 'Admin'}';

    Map<String, dynamic>? found;
    for (final candidate in store.all(store.users)) {
      if ('${candidate['username'] ?? ''}'.toLowerCase() ==
          username.toLowerCase()) {
        found = candidate;
        break;
      }
    }

    final passwordOk =
        found != null && verifyPassword(password, '${found['password']}');
    if (found == null || !passwordOk) {
      return _err(
        found != null && found['active'] == false
            ? 'This account is disabled. Contact the admin.'
            : 'Incorrect username or password',
        status: 401,
      );
    }

    final user = found;
    final role = '${user['role']}';
    if ((loginRole == 'Admin' && role != 'Admin') ||
        (loginRole == 'Staff' && role == 'Admin')) {
      return _err(
        loginRole == 'Staff'
            ? 'This account is not a staff account. Choose Admin login instead.'
            : 'This account is not an admin account. Choose Staff login instead.',
        status: 403,
      );
    }
    if (user['active'] == false) {
      return _err('This account is disabled. Contact the admin.', status: 403);
    }

    final businessIds =
        (user['businessIds'] as List?)?.cast<String>().toList() ?? <String>[];
    final activeBusinessId = businessIds.isNotEmpty ? businessIds.first : '';

    final token = newId().replaceAll('-', '') + newId().replaceAll('-', '');
    store.put(store.sessions, token, {
      'token': token,
      'userId': user['id'],
      'activeBusinessId': activeBusinessId,
      'createdAt': iso(DateTime.now()),
    });

    final auth = _Auth(
      token: token,
      session: store.session(token)!,
      user: user,
      businessId: activeBusinessId,
    );
    if (activeBusinessId.isNotEmpty) {
      _log(auth, 'LOGIN', 'Signed in');
    }

    return _ok({
      'token': token,
      'user': _publicUser(user),
      'activeBusinessId': activeBusinessId,
    });
  }

  Future<Response> _logout(Request request) async {
    final auth = _auth(request);
    if (auth == null) return _ok({'ok': true});
    if (auth.businessId.isNotEmpty) _log(auth, 'LOGOUT', 'Signed out');
    store.remove(store.sessions, auth.token);
    return _ok({'ok': true});
  }

  Future<Response> _me(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    return _ok({
      'user': _publicUser(a.user),
      'profile': store.profile(),
      'activeBusinessId': a.businessId,
      'businesses': _visibleBusinesses(a)
          .map(
            (b) => {
              'id': b['id'],
              'name': b['name'],
              'accent': b['accent'] ?? '',
            },
          )
          .toList(),
    });
  }

  Future<Response> _switchBusiness(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    final body = await _body(request);
    final businessId = '${body['businessId'] ?? ''}';
    final allowed = _visibleBusinesses(a).any((b) => b['id'] == businessId);
    if (!allowed)
      return _err('You do not have access to that business.', status: 403);
    a.session['activeBusinessId'] = businessId;
    store.put(store.sessions, a.token, a.session);
    return _ok({'activeBusinessId': businessId});
  }

  // ------------------------------------------------------------- businesses

  Future<Response> _listBusinesses(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    return _ok({
      'businesses': _visibleBusinesses(a)
          .map(
            (b) => {
              'id': b['id'],
              'name': b['name'],
              'accent': b['accent'] ?? '',
              'createdAt': b['createdAt'],
            },
          )
          .toList(),
    });
  }

  Future<Response> _createBusiness(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'business.add')) {
      return _err("You don't have access to add businesses.", status: 403);
    }
    final body = await _body(request);
    final cleanName = '${body['name'] ?? ''}'.trim();
    if (cleanName.length < 2 || cleanName.length > 40) {
      return _err('Business names must be 2 to 40 characters.');
    }
    final taken = store
        .all(store.businesses)
        .any((b) => '${b['name']}'.toLowerCase() == cleanName.toLowerCase());
    if (taken) return _err('That business name is already in use.');

    final slug = cleanName
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    final id = '$slug-${newId().replaceAll('-', '').substring(0, 6)}';

    store.put(store.businesses, id, {
      'id': id,
      'name': cleanName,
      'createdAt': iso(DateTime.now()),
      'sortOrder': store.all(store.businesses).length,
      'accent': '${body['accent'] ?? ''}',
      'categories': <Object>[],
      'items': <Object>[],
      'sales': <Object>[],
      'stockMovements': <Object>[],
      'history': <Object>[],
      'requests': <Object>[],
      'preferences': {'compactCards': false, 'lowStockThreshold': 5},
    });

    final admin = store
        .all(store.users)
        .firstWhere(
          (u) => u['role'] == 'Admin',
          orElse: () => <String, dynamic>{},
        );
    if (admin.isNotEmpty) {
      final ids = (admin['businessIds'] as List?)?.cast<String>() ?? <String>[];
      if (!ids.contains(id)) {
        ids.add(id);
        admin['businessIds'] = ids;
        store.put(store.users, '${admin['id']}', admin);
      }
    }

    _log(a, 'BUSINESS_ADDED', cleanName, businessId: id);
    return _ok({'business': store.business(id)});
  }

  Future<Response> _renameBusiness(Request request, String id) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'business.rename')) {
      return _err("You don't have access to rename businesses.", status: 403);
    }
    final business = store.business(id);
    final body = await _body(request);
    final cleanName = '${body['name'] ?? ''}'.trim();
    if (business == null || cleanName.length < 2 || cleanName.length > 40) {
      return _err('Business names must be 2 to 40 characters.');
    }
    final taken = store
        .all(store.businesses)
        .any(
          (b) =>
              b['id'] != id &&
              '${b['name']}'.toLowerCase() == cleanName.toLowerCase(),
        );
    if (taken) return _err('That business name is already in use.');
    business['name'] = cleanName;
    store.put(store.businesses, id, business);
    _log(a, 'BUSINESS_RENAMED', cleanName, businessId: id);
    return _ok({'business': business});
  }

  // ----------------------------------------------------------- preferences

  Future<Response> _getPreferences(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    return _ok({'preferences': store.preferences(a.businessId)});
  }

  Future<Response> _patchPreferences(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    final body = await _body(request);
    final merged = store.preferences(a.businessId);
    if (body.containsKey('compactCards')) {
      merged['compactCards'] = body['compactCards'] == true;
    }
    if (body.containsKey('lowStockThreshold')) {
      final raw = num.tryParse('${body['lowStockThreshold']}') ?? 0;
      merged['lowStockThreshold'] = raw.floor().clamp(0, 100000);
    }
    final business = store.business(a.businessId);
    if (business == null) return _err('Business not found.', status: 404);
    business['preferences'] = merged;
    store.put(store.businesses, a.businessId, business);
    return _ok({'preferences': merged});
  }

  Future<Response> _getCategories(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    final business = store.business(a.businessId);
    final stored = (business?['categories'] as List?) ?? const [];
    final names = stored.map((c) => '${(c as Map)['name']}').toSet().toList()
      ..sort();
    final merged = {...seedCategories, ...names}.toList()..sort();
    return _ok({'categories': merged});
  }

  // --------------------------------------------------------------- products

  List<Map<String, dynamic>> _productsOf(String businessId) {
    final items = store.whereBusiness(store.products, businessId);
    items.sort((a, b) {
      final left = parseInstant('${a['createdAt']}') ?? DateTime.utc(1970);
      final right = parseInstant('${b['createdAt']}') ?? DateTime.utc(1970);
      return right.compareTo(left);
    });
    return items;
  }

  List<Map<String, dynamic>> _consumeBatches(
    List<Map<String, dynamic>> source,
    int quantity,
  ) {
    final batches =
        source.map((batch) => Map<String, dynamic>.from(batch)).toList()
          ..sort((a, b) {
            final left = '${a['expiryDate'] ?? ''}';
            final right = '${b['expiryDate'] ?? ''}';
            if (left.isEmpty) return right.isEmpty ? 0 : 1;
            if (right.isEmpty) return -1;
            return left.compareTo(right);
          });
    var remaining = quantity;
    final updated = <Map<String, dynamic>>[];
    for (final batch in batches) {
      final batchQuantity =
          num.tryParse('${batch['quantity'] ?? 0}')?.toInt() ?? 0;
      final used = batchQuantity < remaining ? batchQuantity : remaining;
      remaining -= used;
      final left = batchQuantity - used;
      if (left > 0) updated.add({...batch, 'quantity': left});
    }
    return updated;
  }

  Future<Response> _listProducts(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    return _ok({'products': _productsOf(a.businessId)});
  }

  void _ensureCategory(String businessId, String? category) {
    if (category == null || category.trim().isEmpty) return;
    final business = store.business(businessId);
    if (business == null) return;
    final list =
        (business['categories'] as List?)?.cast<Object>() ?? <Object>[];
    final exists = list.any((c) => '${(c as Map)['name']}' == category);
    if (!exists) {
      list.add({'id': newId(), 'businessId': businessId, 'name': category});
      business['categories'] = list;
      store.put(store.businesses, businessId, business);
    }
  }

  Future<Response> _createProduct(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'product.add')) {
      return _err("You don't have access to add products.", status: 403);
    }
    final body = await _body(request);
    final name = '${body['name'] ?? ''}'.trim();
    final category = '${body['category'] ?? ''}';
    final price = num.tryParse('${body['price'] ?? ''}');
    final quantityRaw = num.tryParse('${body['quantity'] ?? ''}');
    final quantityInt =
        quantityRaw != null && quantityRaw == quantityRaw.roundToDouble()
        ? quantityRaw.toInt()
        : null;
    final expiryDate = '${body['expiryDate'] ?? ''}';
    final expiry = DateTime.tryParse(expiryDate);
    final today = DateTime.now();
    final validExpiry =
        expiry != null &&
        !DateTime(
          expiry.year,
          expiry.month,
          expiry.day,
        ).isBefore(DateTime(today.year, today.month, today.day));

    if (name.isEmpty ||
        category.isEmpty ||
        price == null ||
        price < 0 ||
        price > 1000000 ||
        quantityInt == null ||
        quantityInt < 0 ||
        quantityInt > 100000 ||
        (quantityInt > 0 && !validExpiry)) {
      return _err('Check the product name, category, price, and stock amount.');
    }

    final existing = _productsOf(a.businessId);
    if (existing.any(
      (p) => '${p['name']}'.trim().toLowerCase() == name.toLowerCase(),
    )) {
      return _err('A product with this name already exists.');
    }
    final barcode = '${body['barcode'] ?? ''}'.trim();
    if (barcode.isNotEmpty &&
        existing.any(
          (p) =>
              '${p['barcode'] ?? p['code'] ?? p['sku'] ?? ''}'
                  .trim()
                  .toLowerCase() ==
              barcode.toLowerCase(),
        )) {
      return _err('That barcode is already assigned to another product.');
    }

    final id = newId();
    final record = <String, dynamic>{
      'id': id,
      'businessId': a.businessId,
      'name': name,
      'category': category,
      'store': '${body['store'] ?? ''}',
      'emoji': '${body['emoji'] ?? ''}',
      'photo': '${body['photo'] ?? ''}',
      'barcode': barcode,
      'price': price,
      'quantity': quantityInt,
      'catalogListed': true,
      'checkoutQuantity': quantityInt,
      'priceCents': (price * 100).round(),
      'createdAt': iso(DateTime.now()),
      'lastStockUpdateAt': quantityInt > 0 ? iso(DateTime.now()) : '',
      'batches': quantityInt > 0
          ? [
              {
                'id': newId(),
                'quantity': quantityInt,
                'expiryDate': expiryDate,
                'receivedAt': iso(DateTime.now()),
              },
            ]
          : <Map<String, dynamic>>[],
      'lowStockThreshold': 5,
    };
    store.put(store.products, id, record);

    if (quantityInt > 0) {
      store.recordStockMovement(
        businessId: a.businessId,
        itemId: id,
        direction: 'IN',
        quantity: quantityInt,
        userId: '${a.user['id']}',
        userName: '${a.user['name'] ?? a.user['username']}',
        role: '${a.user['role']}',
      );
    }
    _ensureCategory(a.businessId, category);
    _log(
      a,
      'PRODUCT_ADDED',
      '$name · $quantityInt units${quantityInt > 0 ? ' · expires $expiryDate' : ''}',
    );
    return _ok({'product': record});
  }

  Future<Response> _editProduct(Request request, String id) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'product.edit')) {
      return _err("You don't have access to edit products.", status: 403);
    }
    var product = store.byId(store.products, id);
    if (product == null || product['businessId'] != a.businessId) {
      return _err('Product could not be found.', status: 404);
    }
    final body = await _body(request);
    // Reload after reading the request body so a stock update that completed
    // while the body was arriving is not overwritten by this stale snapshot.
    product = store.byId(store.products, id);
    if (product == null || product['businessId'] != a.businessId) {
      return _err('Product could not be found.', status: 404);
    }
    final name = '${body['name'] ?? product['name'] ?? ''}'.trim();
    final price = num.tryParse('${body['price'] ?? product['price'] ?? ''}');
    if (name.isEmpty || price == null || price < 0 || price > 1000000) {
      return _err('Enter a product name and valid price.');
    }
    final duplicate = _productsOf(a.businessId).any(
      (p) =>
          p['id'] != id &&
          '${p['name']}'.trim().toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) return _err('A product with this name already exists.');
    final barcode = '${body['barcode'] ?? product['barcode'] ?? ''}'.trim();
    if (barcode.isNotEmpty &&
        _productsOf(a.businessId).any(
          (p) =>
              p['id'] != id &&
              '${p['barcode'] ?? p['code'] ?? p['sku'] ?? ''}'
                      .trim()
                      .toLowerCase() ==
                  barcode.toLowerCase(),
        )) {
      return _err('That barcode is already assigned to another product.');
    }

    for (final field in [
      'name',
      'category',
      'store',
      'emoji',
      'photo',
      'barcode',
      'price',
      'lowStockThreshold',
    ]) {
      if (body.containsKey(field)) product[field] = body[field];
    }
    product['id'] = id;
    product['businessId'] = a.businessId;
    product['name'] = name;
    product['price'] = price;
    product['barcode'] = barcode;
    product['priceCents'] = (price * 100).round();
    store.put(store.products, id, product);
    if (product['category'] is String) {
      _ensureCategory(a.businessId, '${product['category']}');
    }
    _log(a, 'PRODUCT_EDITED', name);
    return _ok({'product': product});
  }

  Future<Response> _publishProduct(Request request, String id) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'product.publish')) {
      return _err("You don't have access to publish products.", status: 403);
    }
    var product = store.byId(store.products, id);
    if (product == null || product['businessId'] != a.businessId) {
      return _err('Product could not be found.', status: 404);
    }
    product['checkoutQuantity'] =
        num.tryParse('${product['quantity'] ?? 0}')?.toInt() ?? 0;
    product['catalogListed'] = true;
    store.put(store.products, id, product);
    _log(a, 'PRODUCT_PUBLISHED', '${product['name']} added to checkout');
    return _ok({'product': product});
  }

  Future<Response> _catalogMovement(Request request, String id) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'product.edit'))
      return _err("You don't have access to move product stock.", status: 403);
    final product = store.byId(store.products, id);
    if (product == null || product['businessId'] != a.businessId)
      return _err('Product could not be found.', status: 404);
    final body = await _body(request);
    final quantity = num.tryParse('${body['quantity'] ?? ''}');
    final direction = '${body['direction'] ?? ''}';
    if (quantity == null ||
        quantity != quantity.roundToDouble() ||
        quantity < 1 ||
        quantity > 100000 ||
        !['TO_PRODUCTS', 'TO_INVENTORY'].contains(direction))
      return _err('Enter a valid stock transfer quantity.');
    final amount = quantity.toInt();
    final total = num.tryParse('${product['quantity'] ?? 0}')?.toInt() ?? 0;
    final listed = num.tryParse(
          '${product['checkoutQuantity'] ?? (product['catalogListed'] == false ? 0 : total)}',
        )?.toInt() ??
        0;
    final inventory = total - listed;
    if (direction == 'TO_PRODUCTS' && amount > inventory)
      return _err('Only $inventory units are available in Inventory.');
    if (direction == 'TO_INVENTORY' && amount > listed)
      return _err('Only $listed units are available in Products.');
    final next = direction == 'TO_PRODUCTS' ? listed + amount : listed - amount;
    product['checkoutQuantity'] = next;
    product['catalogListed'] = next > 0;
    store.put(store.products, id, product);
    _log(
      a,
      direction == 'TO_PRODUCTS' ? 'MOVED_TO_PRODUCTS' : 'MOVED_TO_INVENTORY',
      '${product['name']} · $amount units',
    );
    return _ok({'product': product});
  }

  Future<Response> _deleteProduct(Request request, String id) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'product.delete')) {
      return _err("You don't have access to remove products.", status: 403);
    }
    final product = store.byId(store.products, id);
    if (product == null || product['businessId'] != a.businessId) {
      return _err('Product could not be found.', status: 404);
    }
    store.remove(store.products, id);
    _log(a, 'PRODUCT_DELETED', '${product['name']}');
    return _ok({
      'removed': [product],
    });
  }

  Future<Response> _removeProducts(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'product.delete')) {
      return _err("You don't have access to remove products.", status: 403);
    }
    final body = await _body(request);
    final ids = (body['ids'] as List?)?.map((e) => '$e').toList() ?? <String>[];
    final removed = <Map<String, dynamic>>[];
    for (final id in ids) {
      final product = store.byId(store.products, id);
      if (product == null || product['businessId'] != a.businessId) continue;
      store.remove(store.products, id);
      removed.add(product);
      _log(a, 'PRODUCT_DELETED', '${product['name']}');
    }
    return _ok({'removed': removed});
  }

  Future<Response> _stockMovement(Request request, String id) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'stock.add')) {
      return _err("You don't have access to change stock.", status: 403);
    }
    var product = store.byId(store.products, id);
    if (product == null || product['businessId'] != a.businessId) {
      return _err('Product could not be found.', status: 404);
    }
    final body = await _body(request);
    // Re-read stock after the async body read so concurrent changes are
    // applied to the latest quantity on this server isolate.
    product = store.byId(store.products, id);
    if (product == null || product['businessId'] != a.businessId) {
      return _err('Product could not be found.', status: 404);
    }
    final quantity = num.tryParse('${body['quantity'] ?? ''}');
    final direction = '${body['direction'] ?? 'IN'}'.toUpperCase();
    final current = num.tryParse('${product['quantity'] ?? 0}')?.toInt() ?? 0;

    if (direction != 'IN' && direction != 'OUT') {
      return _err('Choose whether stock is going in or out.');
    }

    if (quantity == null ||
        quantity != quantity.roundToDouble() ||
        quantity < 1 ||
        quantity > 100000) {
      return _err('Enter a whole quantity from 1 to 100,000.');
    }
    final amount = quantity.toInt();
    final name = '${product['name']}';
    final currentBatches =
        (product['batches'] as List?)
            ?.map((batch) => Map<String, dynamic>.from(batch as Map))
            .toList() ??
        <Map<String, dynamic>>[];
    if (currentBatches.isEmpty && current > 0) {
      currentBatches.add({
        'id': 'legacy-$id',
        'quantity': current,
        'expiryDate': '',
        'receivedAt': '${product['createdAt'] ?? ''}',
      });
    }
    final now = iso(DateTime.now());

    if (direction == 'OUT') {
      if (amount > current) {
        return _err('Only $current left of $name.');
      }
      product['quantity'] = current - amount;
      final checkoutQuantity =
          num.tryParse(
            '${product['checkoutQuantity'] ?? (product['catalogListed'] == false ? 0 : current)}',
          )?.toInt() ??
          0;
      product['checkoutQuantity'] = checkoutQuantity > current - amount
          ? current - amount
          : checkoutQuantity;
      if (product['checkoutQuantity'] == 0) product['catalogListed'] = false;
      product['batches'] = _consumeBatches(currentBatches, amount);
      product['lastStockUpdateAt'] = now;
      store.put(store.products, id, product);
      store.recordStockMovement(
        businessId: a.businessId,
        itemId: id,
        direction: 'OUT',
        quantity: amount,
        userId: '${a.user['id']}',
        userName: '${a.user['name'] ?? a.user['username']}',
        role: '${a.user['role']}',
      );
      _log(a, 'STOCK_DEDUCTED', '$name · $amount units');
      return _ok({'product': product});
    }

    if (current + amount > 100000) {
      return _err('Stock cannot exceed 100,000 units.');
    }
    final expiryDate = '${body['expiryDate'] ?? ''}';
    final expiry = DateTime.tryParse(expiryDate);
    final today = DateTime.now();
    if (expiry == null ||
        DateTime(
          expiry.year,
          expiry.month,
          expiry.day,
        ).isBefore(DateTime(today.year, today.month, today.day))) {
      return _err(
        'Choose a valid expiry date today or later for this stock batch.',
      );
    }
    product['quantity'] = current + amount;
    product['batches'] = [
      ...currentBatches,
      {
        'id': newId(),
        'quantity': amount,
        'expiryDate': expiryDate,
        'receivedAt': now,
      },
    ];
    product['lastStockUpdateAt'] = now;
    store.put(store.products, id, product);
    store.recordStockMovement(
      businessId: a.businessId,
      itemId: id,
      direction: 'IN',
      quantity: amount,
      userId: '${a.user['id']}',
      userName: '${a.user['name'] ?? a.user['username']}',
      role: '${a.user['role']}',
    );
    _log(a, 'STOCK_ADDED', '$name · $amount units · expires $expiryDate');
    return _ok({'product': product});
  }

  // ------------------------------------------------------------------ sales

  Future<Response> _listSales(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    final sales = store.whereBusiness(store.sales, a.businessId)
      ..sort((x, y) {
        final left = parseInstant('${x['timestamp']}') ?? DateTime.utc(1970);
        final right = parseInstant('${y['timestamp']}') ?? DateTime.utc(1970);
        return left.compareTo(right);
      });
    return _ok({'sales': sales});
  }

  Future<Response> _createSale(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'checkout.create')) {
      return _err("You don't have access to checkout.", status: 403);
    }
    final body = await _body(request);
    final lines = (body['lines'] as List?) ?? const [];
    final products = _productsOf(a.businessId);

    final resolved = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final raw in lines) {
      final line = Map<String, dynamic>.from(raw as Map);
      final id = '${line['id'] ?? ''}';
      final qty = num.tryParse('${line['quantity'] ?? ''}');
      Map<String, dynamic>? product;
      for (final candidate in products) {
        if (candidate['id'] == id) {
          product = candidate;
          break;
        }
      }
      if (product == null ||
          qty == null ||
          qty != qty.roundToDouble() ||
          qty < 1 ||
          !seen.add(id)) {
        return _err('Review the checkout quantities.');
      }
      final current = num.tryParse('${product['quantity'] ?? 0}')?.toInt() ?? 0;
      final available =
          num.tryParse(
            '${product['checkoutQuantity'] ?? (product['catalogListed'] == false ? 0 : current)}',
          )?.toInt() ??
          0;
      if (qty.toInt() > available) {
        return _err('Only $available left of ${product['name']} in Products.');
      }
      final unitPriceCents = product['priceCents'] is int
          ? product['priceCents'] as int
          : ((num.tryParse('${product['price'] ?? 0}') ?? 0) * 100).round();
      resolved.add({
        'product': product,
        'qty': qty.toInt(),
        'unitPriceCents': unitPriceCents,
        'subtotalCents': unitPriceCents * qty.toInt(),
      });
    }
    if (resolved.isEmpty) return _err('Add a product to the checkout first.');

    // Deduct stock and persist the sale in one write pass.
    for (final line in resolved) {
      final product = line['product'] as Map<String, dynamic>;
      final current = num.tryParse('${product['quantity'] ?? 0}')?.toInt() ?? 0;
      final quantity = line['qty'] as int;
      product['quantity'] = current - quantity;
      final listed =
          num.tryParse(
            '${product['checkoutQuantity'] ?? (product['catalogListed'] == false ? 0 : current)}',
          )?.toInt() ??
          0;
      product['checkoutQuantity'] = (listed - quantity).clamp(
        0,
        current - quantity,
      );
      if (product['checkoutQuantity'] == 0) product['catalogListed'] = false;
      final batches =
          (product['batches'] as List?)
              ?.map((batch) => Map<String, dynamic>.from(batch as Map))
              .toList() ??
          <Map<String, dynamic>>[];
      if (batches.isEmpty && current > 0) {
        batches.add({
          'id': 'legacy-${product['id']}',
          'quantity': current,
          'expiryDate': '',
          'receivedAt': '${product['createdAt'] ?? ''}',
        });
      }
      product['batches'] = _consumeBatches(batches, quantity);
      product['lastStockUpdateAt'] = iso(DateTime.now());
      store.put(store.products, '${product['id']}', product);
      store.recordStockMovement(
        businessId: a.businessId,
        itemId: '${product['id']}',
        direction: 'OUT',
        quantity: line['qty'] as int,
        userId: '${a.user['id']}',
        userName: '${a.user['name'] ?? a.user['username']}',
        role: '${a.user['role']}',
      );
    }

    var totalCents = 0;
    for (final line in resolved) {
      totalCents += line['subtotalCents'] as int;
    }

    final sale = <String, dynamic>{
      'id': newId(),
      'businessId': a.businessId,
      'userId': a.user['id'],
      'userName': a.user['name'] ?? a.user['username'],
      'role': a.user['role'],
      'timestamp': iso(DateTime.now()),
      'items': [
        for (final line in resolved)
          {
            'itemId': (line['product'] as Map<String, dynamic>)['id'],
            'nameSnapshot': (line['product'] as Map<String, dynamic>)['name'],
            'unitPriceSnapshot': (line['unitPriceCents'] as int) / 100,
            'unitPriceCents': line['unitPriceCents'],
            'qty': line['qty'],
            'subtotal': (line['subtotalCents'] as int) / 100,
            'subtotalCents': line['subtotalCents'],
          },
      ],
      'total': totalCents / 100,
      'totalCents': totalCents,
    };
    store.put(store.sales, '${sale['id']}', sale);

    final detail = [
      for (final line in resolved)
        '${(line['product'] as Map<String, dynamic>)['name']} × ${line['qty']}',
    ].join(', ');
    _log(a, 'CHECKOUT', '$detail · ${moneyCents(totalCents)}');
    return _ok({'sale': sale});
  }

  // ---------------------------------------------------------------- history

  Future<Response> _history(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    final query = request.url.queryParameters;

    var entries = store.whereBusiness(store.history, a.businessId);
    entries.sort((x, y) {
      final left = parseInstant('${x['timestamp']}') ?? DateTime.utc(1970);
      final right = parseInstant('${y['timestamp']}') ?? DateTime.utc(1970);
      return right.compareTo(left);
    });

    final users = entries.map((e) => '${e['userName']}').toSet().toList()
      ..sort();
    final actions = entries.map((e) => '${e['action']}').toSet().toList()
      ..sort();

    final search = (query['search'] ?? '').trim().toLowerCase();
    if (search.isNotEmpty) {
      entries = entries.where((e) {
        final haystack =
            '${e['userName']} ${e['details']} ${e['action']} ${e['role']}'
                .toLowerCase();
        return haystack.contains(search);
      }).toList();
    }
    final userFilter = query['user'] ?? '';
    if (userFilter.isNotEmpty) {
      entries = entries.where((e) => e['userName'] == userFilter).toList();
    }
    final actionFilter = query['action'] ?? '';
    if (actionFilter.isNotEmpty) {
      entries = entries.where((e) => e['action'] == actionFilter).toList();
    }
    final from = query['from'] ?? '';
    if (from.isNotEmpty) {
      final start = manilaStartOfDay(from);
      entries = entries.where((e) {
        final t = parseInstant('${e['timestamp']}');
        return t != null && !t.isBefore(start);
      }).toList();
    }
    final to = query['to'] ?? '';
    if (to.isNotEmpty) {
      final end = manilaStartOfDay(to).add(const Duration(days: 1));
      entries = entries.where((e) {
        final t = parseInstant('${e['timestamp']}');
        return t != null && t.isBefore(end);
      }).toList();
    }

    final limit = int.tryParse(query['limit'] ?? '') ?? 25;
    final visible = entries.take(limit).toList();

    return _ok({
      'entries': visible,
      'total': entries.length,
      'hasMore': entries.length > visible.length,
      'filters': {'users': users, 'actions': actions},
    });
  }

  // --------------------------------------------------------------- requests

  Future<Response> _listRequests(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 30));
    for (final item in List<Map<String, dynamic>>.from(
      store.whereBusiness(store.requests, a.businessId),
    )) {
      if ('${item['status'] ?? 'pending'}' == 'pending') continue;
      final resolvedAt = parseInstant('${item['resolvedAt'] ?? item['date']}');
      if (resolvedAt != null && resolvedAt.isBefore(cutoff)) {
        store.remove(store.requests, '${item['id']}');
      }
    }
    final items = store.whereBusiness(store.requests, a.businessId)
      ..sort((x, y) {
        final leftQueue = (x['queueNumber'] as num?)?.toInt() ?? 0;
        final rightQueue = (y['queueNumber'] as num?)?.toInt() ?? 0;
        if (leftQueue > 0 && rightQueue > 0) {
          return leftQueue.compareTo(rightQueue);
        }
        final left = parseInstant('${x['date']}') ?? DateTime.utc(1970);
        final right = parseInstant('${y['date']}') ?? DateTime.utc(1970);
        final byDate = left.compareTo(right);
        return byDate != 0 ? byDate : leftQueue.compareTo(rightQueue);
      });
    return _ok({'requests': items});
  }

  Future<Response> _createRequest(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'request.create') && !_isAdmin(a)) {
      return _err("You don't have access to create requests.", status: 403);
    }
    final body = await _body(request);
    final type = '${body['type'] ?? ''}'.trim();
    final details = '${body['details'] ?? ''}'.trim();
    if (type.isEmpty || details.isEmpty) {
      return _err('Choose a request type and enter details.');
    }
    final record = <String, dynamic>{
      'id': newId(),
      'businessId': a.businessId,
      'userId': a.user['id'],
      'userName': a.user['name'] ?? a.user['username'],
      'name': a.user['name'] ?? a.user['username'],
      'type': type,
      'product': details,
      'quantity': 1,
      'status': 'pending',
      'date': iso(DateTime.now()),
      'queueNumber':
          store
              .all(store.requests)
              .where((item) => item['businessId'] == a.businessId)
              .fold<int>(
                0,
                (max, item) =>
                    ((item['queueNumber'] as num?)?.toInt() ?? 0) > max
                    ? ((item['queueNumber'] as num?)?.toInt() ?? 0)
                    : max,
              ) +
          1,
    };
    store.put(store.requests, '${record['id']}', record);
    _log(a, 'STOCK_REQUESTED', '$type · $details');
    return _ok({'request': record});
  }

  Future<Response> _resolveRequest(Request request, String id) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    // Staff submit requests; managers and admins resolve them.
    if (_isAdmin(a) || '${a.user['role']}' == 'Manager') {
      // allowed
    } else {
      return _err("You don't have access to resolve requests.", status: 403);
    }
    final record = store.byId(store.requests, id);
    if (record == null || record['businessId'] != a.businessId) {
      return _err('Request could not be found.', status: 404);
    }
    final body = await _body(request);
    final status = '${body['status'] ?? ''}'.toLowerCase();
    if (!['approved', 'denied'].contains(status)) {
      return _err('Choose approve or deny.');
    }
    if ('${record['status'] ?? 'pending'}' != 'pending') {
      return _err('This request was already handled.');
    }
    record['status'] = status;
    record['resolvedAt'] = DateTime.now().toUtc().toIso8601String();
    store.put(store.requests, id, record);
    _log(
      a,
      status == 'approved' ? 'REQUEST_APPROVED' : 'REQUEST_DENIED',
      '${record['name']} · ${record['type']} · ${record['product']}',
    );
    return _ok({'request': record});
  }

  // ----------------------------------------------------------------- users

  Future<Response> _listUsers(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'account.manage')) {
      return _err("You don't have access to manage accounts.", status: 403);
    }
    final accounts = store
        .all(store.users)
        .where((u) => u['role'] != 'Admin')
        .map(_publicUser)
        .toList();
    return _ok({'accounts': accounts});
  }

  Future<Response> _createUser(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'account.create')) {
      return _err("You don't have access to create accounts.", status: 403);
    }
    final body = await _body(request);
    final username = '${body['username'] ?? ''}'.trim();
    final name = '${body['name'] ?? ''}'.trim();
    final email = '${body['email'] ?? ''}'.trim();
    final password = '${body['password'] ?? ''}';
    if ('${body['role'] ?? ''}' == 'Admin') {
      return _err(
        'Admin accounts must be created from the owner console.',
        status: 403,
      );
    }
    final role = '${body['role'] ?? 'Staff'}' == 'Manager'
        ? 'Manager'
        : 'Staff';
    final businessIds =
        (body['businessIds'] as List?)?.map((e) => '$e').toList() ?? <String>[];

    if (!RegExp(r'^[^\s]{3,20}$').hasMatch(username)) {
      return _err('Username must be 3 to 20 characters with no spaces.');
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return _err('Enter a valid email address.');
    }
    if (password.length < 8)
      return _err('Password must be at least 8 characters.');
    if (name.isEmpty) return _err("Enter the staff member's name.");

    final existing = store.all(store.users);
    if (existing.any(
          (u) =>
              '${u['username'] ?? ''}'.toLowerCase() == username.toLowerCase(),
        ) ||
        username.toLowerCase() == 'admintm') {
      return _err('That username is already in use.');
    }
    if (existing.any(
      (u) => '${u['email'] ?? ''}'.toLowerCase() == email.toLowerCase(),
    )) {
      return _err('That email address is already in use.');
    }
    if (businessIds.isEmpty ||
        businessIds.any((id) => store.business(id) == null)) {
      return _err('Assign this staff account to at least one business.');
    }

    final record = <String, dynamic>{
      'id': newId(),
      'username': username,
      'name': name,
      'email': email,
      'password': hashPassword(password),
      'role': role,
      'active': true,
      'businessIds': businessIds,
    };
    store.put(store.users, '${record['id']}', record);
    _log(a, 'ACCOUNT_CREATED', '$username · $role');
    return _ok({'account': _publicUser(record)});
  }

  Future<Response> _setUserActive(Request request, String id) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'account.manage')) {
      return _err("You don't have access to manage accounts.", status: 403);
    }
    final account = store.byId(store.users, id);
    if (account == null || account['role'] == 'Admin') {
      return _err('Account could not be found.', status: 404);
    }
    final body = await _body(request);
    account['active'] = body['active'] == true;
    store.put(store.users, id, account);
    _log(
      a,
      account['active'] == true ? 'ACCOUNT_ENABLED' : 'ACCOUNT_DISABLED',
      '${account['username']}',
    );
    return _ok({'account': _publicUser(account)});
  }

  Future<Response> _resetPassword(Request request, String id) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'account.manage')) {
      return _err("You don't have access to reset passwords.", status: 403);
    }
    final body = await _body(request);
    final password = '${body['password'] ?? ''}';
    if (password.length < 8) {
      return _err('Password must be at least 8 characters.');
    }
    final account = store.byId(store.users, id);
    if (account == null || account['role'] == 'Admin') {
      return _err('Account could not be found.', status: 404);
    }
    account['password'] = hashPassword(password);
    store.put(store.users, id, account);
    _log(a, 'PASSWORD_RESET', '${account['username']}');
    return _ok({'ok': true});
  }

  // ----------------------------------------------------------- owner console

  Future<Response> _ownerLogin(Request request) async {
    if (ownerAccessCode.isEmpty) {
      return _err(
        'Owner console is not configured. Set the OWNER_ACCESS_CODE '
        'environment variable before starting the server.',
        status: 503,
      );
    }
    final now = DateTime.now().toUtc();
    if (_ownerLockedUntil != null && now.isBefore(_ownerLockedUntil!)) {
      final seconds = _ownerLockedUntil!.difference(now).inSeconds + 1;
      return _err(
        'Too many attempts. Try again in $seconds second(s).',
        status: 429,
      );
    }
    final body = await _body(request);
    final code = '${body['accessCode'] ?? ''}';
    if (!_constantTimeEquals(code, ownerAccessCode)) {
      _ownerFailures++;
      if (_ownerFailures >= 5) {
        _ownerFailures = 0;
        _ownerLockedUntil = now.add(const Duration(seconds: 60));
        return _err('Too many attempts. Locked for 60 seconds.', status: 429);
      }
      return _err('Incorrect owner access code.', status: 401);
    }
    _ownerFailures = 0;
    _ownerLockedUntil = null;

    // Drop expired owner sessions while we are here.
    for (final session in store.all(store.ownerSessions)) {
      final expires = parseInstant('${session['expiresAt']}');
      if (expires == null || expires.isBefore(now)) {
        store.remove(store.ownerSessions, '${session['token']}');
      }
    }

    final token = newId().replaceAll('-', '') + newId().replaceAll('-', '');
    final expiresAt = now.add(ownerSessionTtl);
    store.put(store.ownerSessions, token, {
      'token': token,
      'createdAt': iso(now),
      'expiresAt': iso(expiresAt),
    });
    return _ok({'token': token, 'expiresAt': iso(expiresAt)});
  }

  Future<Response> _ownerLogout(Request request) async {
    final token = _bearer(request);
    if (token.isNotEmpty) store.remove(store.ownerSessions, token);
    return _ok({'ok': true});
  }

  Future<Response> _ownerMe(Request request) async {
    final owner = _ownerAuth(request);
    if (owner == null) {
      return _err('Owner console is locked or expired.', status: 401);
    }
    final session = store.ownerSession(owner.token);
    return _ok({'ok': true, 'expiresAt': session?['expiresAt']});
  }

  Future<Response> _ownerListAdmins(Request request) async {
    final owner = _ownerAuth(request);
    if (owner == null) {
      return _err('Owner console is locked or expired.', status: 401);
    }
    final admins = store
        .all(store.users)
        .where((u) => u['role'] == 'Admin')
        .map(_publicUser)
        .toList();
    return _ok({'admins': admins});
  }

  Future<Response> _ownerCreateAdmin(Request request) async {
    final owner = _ownerAuth(request);
    if (owner == null) {
      return _err('Owner console is locked or expired.', status: 401);
    }
    final body = await _body(request);
    final username = '${body['username'] ?? ''}'.trim();
    final name = '${body['name'] ?? ''}'.trim();
    final email = '${body['email'] ?? ''}'.trim();
    final password = '${body['password'] ?? ''}';
    final rawBusinessIds =
        (body['businessIds'] as List?)?.map((e) => '$e').toList() ?? <String>[];
    final businessIds = <String>[];
    for (final id in rawBusinessIds) {
      if (!businessIds.contains(id)) businessIds.add(id);
    }

    if (!RegExp(r'^[^\s]{3,20}$').hasMatch(username)) {
      return _err('Username must be 3 to 20 characters with no spaces.');
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return _err('Enter a valid email address.');
    }
    if (password.length < 8) {
      return _err('Password must be at least 8 characters.');
    }
    if (name.isEmpty) return _err("Enter the admin's name.");

    final existing = store.all(store.users);
    if (existing.any(
          (u) =>
              '${u['username'] ?? ''}'.toLowerCase() == username.toLowerCase(),
        ) ||
        username.toLowerCase() == 'admintm') {
      return _err('That username is already in use.');
    }
    if (existing.any(
      (u) => '${u['email'] ?? ''}'.toLowerCase() == email.toLowerCase(),
    )) {
      return _err('That email address is already in use.');
    }
    if (businessIds.isEmpty ||
        businessIds.any((id) => store.business(id) == null)) {
      return _err('Assign this admin to at least one business.');
    }

    final record = <String, dynamic>{
      'id': newId(),
      'username': username,
      'name': name,
      'email': email,
      'password': hashPassword(password),
      'role': 'Admin',
      'active': true,
      'businessIds': businessIds,
    };
    store.put(store.users, '${record['id']}', record);
    _logOwner('ADMIN_CREATED', '$username · Admin', businessIds.first);
    return _ok({'admin': _publicUser(record)});
  }

  Future<Response> _ownerSetAdminActive(Request request, String id) async {
    final owner = _ownerAuth(request);
    if (owner == null) {
      return _err('Owner console is locked or expired.', status: 401);
    }
    final account = store.byId(store.users, id);
    if (account == null || account['role'] != 'Admin') {
      return _err('Admin account not found.', status: 404);
    }
    final body = await _body(request);
    final active = body['active'] == true;
    if (!active) {
      final activeAdmins = store
          .all(store.users)
          .where((u) => u['role'] == 'Admin' && u['active'] != false)
          .toList();
      if (activeAdmins.length <= 1) {
        return _err('At least one active admin account is required.');
      }
    }
    account['active'] = active;
    store.put(store.users, id, account);
    final businessIds =
        (account['businessIds'] as List?)?.map((e) => '$e').toList() ??
        <String>[];
    _logOwner(
      active ? 'ADMIN_ENABLED' : 'ADMIN_DISABLED',
      '${account['username']}',
      businessIds.isNotEmpty ? businessIds.first : _firstBusinessId(),
    );
    return _ok({'admin': _publicUser(account)});
  }

  Future<Response> _ownerResetPassword(Request request, String id) async {
    final owner = _ownerAuth(request);
    if (owner == null) {
      return _err('Owner console is locked or expired.', status: 401);
    }
    final body = await _body(request);
    final password = '${body['password'] ?? ''}';
    if (password.length < 8) {
      return _err('Password must be at least 8 characters.');
    }
    final account = store.byId(store.users, id);
    if (account == null || account['role'] != 'Admin') {
      return _err('Admin account not found.', status: 404);
    }
    account['password'] = hashPassword(password);
    store.put(store.users, id, account);
    final businessIds =
        (account['businessIds'] as List?)?.map((e) => '$e').toList() ??
        <String>[];
    _logOwner(
      'ADMIN_PASSWORD_RESET',
      '${account['username']}',
      businessIds.isNotEmpty ? businessIds.first : _firstBusinessId(),
    );
    return _ok({'ok': true});
  }

  bool _constantTimeEquals(String left, String right) {
    final a = left.codeUnits;
    final b = right.codeUnits;
    var diff = a.length ^ b.length;
    final max = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < max; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      diff |= x ^ y;
    }
    return diff == 0 && a.length == b.length;
  }

  // ---------------------------------------------------------------- profile

  Future<Response> _getProfile(Request request) async {
    if (_require(request) == null) {
      return _err('Sign in required.', status: 401);
    }
    return _ok({'profile': store.profile()});
  }

  Future<Response> _patchProfile(Request request) async {
    if (_require(request) == null) {
      return _err('Sign in required.', status: 401);
    }
    final body = await _body(request);
    final name = '${body['name'] ?? ''}'.trim();
    if (name.isEmpty) return _err('Enter a display name.');
    store.saveProfile({
      'name': name,
      'email': '${body['email'] ?? ''}'.trim(),
      'photo': '${body['photo'] ?? ''}',
    });
    return _ok({'profile': store.profile()});
  }

  // ---------------------------------------------------------------- reports

  Future<Response> _reports(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    final query = request.url.queryParameters;
    final period = query['period'] ?? 'week';
    final offset = int.tryParse(query['offset'] ?? '0') ?? 0;
    return _ok(buildReport(store, a.businessId, period, offset));
  }

  Future<Response> _bestDay(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    final range = request.url.queryParameters['range'] ?? '30';
    return _ok(buildBestDay(store, a.businessId, range));
  }

  // ------------------------------------------------------------ maintenance

  Future<Response> _resetDemo(Request request) async {
    final a = _require(request);
    if (a == null) return _err('Sign in required.', status: 401);
    if (!can('${a.user['role']}', 'demo.reset')) {
      return _err("You don't have access to reset demo data.", status: 403);
    }
    // Wipe everything (accounts included) and rebuild the original demo set,
    // exactly like `resetDemoData()` did in the browser prototype.
    final keepToken = a.token;
    for (final box in [
      store.businesses,
      store.products,
      store.sales,
      store.movements,
      store.history,
      store.requests,
      store.users,
      store.meta,
      store.sessions,
    ]) {
      box.clear();
    }
    await seedIfEmpty(store);
    store.put(store.sessions, keepToken, {
      'token': keepToken,
      'userId': 'admin-tm',
      'activeBusinessId': 'townmart',
      'createdAt': iso(DateTime.now()),
    });
    a.session['activeBusinessId'] = 'townmart';
    return _ok({'ok': true});
  }
}

class _Auth {
  _Auth({
    required this.token,
    required this.session,
    required this.user,
    required this.businessId,
  });

  final String token;
  final Map<String, dynamic> session;
  final Map<String, dynamic> user;
  final String businessId;
}

/// An unlocked owner-console session. Kept distinct from [_Auth] so owner
/// tokens can never be used for normal APIs and admin tokens cannot reach the
/// owner endpoints.
class _OwnerAuth {
  _OwnerAuth({required this.token});

  final String token;
}
