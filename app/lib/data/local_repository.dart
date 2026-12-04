import 'dart:convert';

import '../core/utils.dart';
import '../models/models.dart';
import 'repository.dart';
import 'seed.dart';
import 'store/store_contract.dart';
import 'store/store_io.dart'
    if (dart.library.js_interop) 'store_web.dart'
    if (dart.library.html) 'store_web.dart';

/// Storage keys, matching the names used by the web prototype.
const _stateKey = 'inventoryPrototypeData';
const _sessionKey = 'inventoryPrototypeSession';
const _activeBusinessKey = 'inventoryActiveBusiness';

/// On-device implementation of [InventoryRepository].
///
/// Every mutation validates input, enforces role permissions, writes the audit
/// history / stock movement records, and then persists the whole document —
/// mirroring the behaviour of `app.js` one function at a time.
class LocalRepository implements InventoryRepository {
  LocalRepository({KeyValueStore? store}) : _store = store ?? createStore();

  final KeyValueStore _store;
  AppData _data = AppData();
  Session? _session;
  String _activeBusinessId = 'townmart';

  // -------------------------------------------------------------- lifecycle

  @override
  Future<void> initialize() async {
    await _store.init();

    final raw = _store.read(_stateKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          var loaded = AppData.fromJson(decoded);
          if (loaded.version != 2) {
            final next = seedData();
            next.users = loaded.users;
            loaded = next;
          }
          _data = loaded;
        }
      } catch (_) {
        // Fall through to a fresh seed when the stored document is unreadable.
      }
    }

    if (_data.businesses.isEmpty) {
      _data = seedData();
      await _persist();
    }

    if (_pruneExpiredRequests()) await _persist();

    final sessionRaw = _store.read(_sessionKey);
    if (sessionRaw != null) {
      try {
        final decoded = jsonDecode(sessionRaw);
        if (decoded is Map<String, dynamic>) {
          _session = Session.fromJson(decoded);
        }
      } catch (_) {
        _session = null;
      }
    }

    _activeBusinessId = _store.read(_activeBusinessKey) ?? 'townmart';
  }

  // ----------------------------------------------------------------- session

  @override
  User? get currentUser {
    final session = _session;
    if (session == null) return null;
    User? match;
    for (final user in _data.users) {
      if (user.id == session.userId && user.active) {
        match = user;
        break;
      }
    }
    if (match == null) return null;
    if (match.businessIds.isEmpty) match.businessIds = <String>['townmart'];
    if (!match.businessIds.contains(_activeBusinessId)) {
      _activeBusinessId = match.businessIds.first;
    }
    return match;
  }

  @override
  String get activeBusinessId => _activeBusinessId;

  @override
  Future<User> login({
    required String username,
    required String password,
    required String role,
  }) async {
    final normalized = username.trim().toLowerCase();
    User? match;
    for (final user in _data.users) {
      if (user.username.toLowerCase() == normalized) {
        match = user;
        break;
      }
    }

    if (match == null || match.password != password) {
      if (match != null && !match.active) {
        throw InventoryException(
          'This account is disabled. Contact the admin.',
        );
      }
      throw InventoryException('Incorrect username or password');
    }

    final wantsAdmin = role == 'Admin';
    if ((wantsAdmin && match.role != 'Admin') ||
        (!wantsAdmin && match.role == 'Admin')) {
      throw InventoryException(
        wantsAdmin
            ? 'This account is not an admin account. Choose Staff login instead.'
            : 'This account is not a staff account. Choose Admin login instead.',
      );
    }

    if (!match.active) {
      throw InventoryException('This account is disabled. Contact the admin.');
    }

    _session = Session(
      userId: match.id,
      createdAt: DateTime.now().toIso8601String(),
    );
    if (match.businessIds.isEmpty) match.businessIds = <String>['townmart'];
    _activeBusinessId = match.businessIds.first;

    await _store.write(_sessionKey, jsonEncode(_session!.toJson()));
    await _store.write(_activeBusinessKey, _activeBusinessId);
    _appendAction('LOGIN', 'Signed in', match);
    await _persist();
    return match;
  }

  @override
  Future<void> logout() async {
    final user = currentUser;
    if (user != null) _appendAction('LOGOUT', 'Signed out', user);
    _session = null;
    await _store.remove(_sessionKey);
    await _persist();
  }

  @override
  Future<void> setActiveBusiness(String businessId) async {
    _activeBusinessId = businessId;
    await _store.write(_activeBusinessKey, businessId);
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

  bool _canAccessBusiness(String businessId) {
    final user = currentUser;
    if (user == null) return false;
    return user.businessIds.contains(businessId);
  }

  @override
  List<Product> products(String businessId) {
    final user = currentUser;
    if (user == null ||
        !Permissions.can(user.role, 'dashboard.view') ||
        !_canAccessBusiness(businessId)) {
      return const <Product>[];
    }
    return _data.businesses[businessId]?.items ?? const <Product>[];
  }

  @override
  List<HistoryEntry> history(String businessId) {
    if (!_canAccessBusiness(businessId)) return const <HistoryEntry>[];
    return _data.businesses[businessId]?.history ?? const <HistoryEntry>[];
  }

  @override
  List<Sale> sales(String businessId) {
    if (!_canAccessBusiness(businessId)) return const <Sale>[];
    return _data.businesses[businessId]?.sales ?? const <Sale>[];
  }

  @override
  List<StockRequest> requests(String businessId) {
    if (!_canAccessBusiness(businessId)) return const <StockRequest>[];
    return _data.businesses[businessId]?.requests ?? const <StockRequest>[];
  }

  @override
  List<User> accounts() {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'account.manage')) {
      return const <User>[];
    }
    return _data.users.where((u) => u.role != 'Admin').toList(growable: false);
  }

  @override
  Profile profile() => _data.profile;

  @override
  BusinessPreferences preferences(String businessId) {
    if (!_canAccessBusiness(businessId)) return const BusinessPreferences();
    return _data.businesses[businessId]?.preferences ??
        const BusinessPreferences();
  }

  // --------------------------------------------------------------- products

  @override
  Future<Product> addProduct(ProductInput input) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'product.add')) {
      throw InventoryException("You don't have access to add products.");
    }
    final business = activeBusiness();
    final name = input.name.trim();
    final price = input.price;
    final quantity = input.quantity;

    if (name.isEmpty ||
        input.category.isEmpty ||
        !price.isFinite ||
        price < 0 ||
        price > 1000000 ||
        quantity < 0 ||
        quantity > 100000) {
      throw InventoryException(
        'Check the product name, category, price, and stock amount.',
      );
    }
    if (quantity > 0 && !_isValidExpiry(input.expiryDate)) {
      throw InventoryException(
        'Choose a valid expiry date today or later for the starting stock.',
      );
    }

    final duplicate = business.items.any(
      (item) => item.name.trim().toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) {
      throw InventoryException('A product with this name already exists.');
    }
    final barcode = input.barcode.trim();
    if (barcode.isNotEmpty &&
        business.items.any(
          (item) => [
            item.barcode,
            item.code ?? '',
          ].any((value) => value.trim().toLowerCase() == barcode.toLowerCase()),
        )) {
      throw InventoryException(
        'This barcode is already assigned to another product.',
      );
    }

    final saved = Product(
      id: makeId(),
      businessId: business.id,
      name: name,
      category: input.category,
      store: input.store,
      priceCents: (price * 100).round(),
      quantity: quantity,
      lowStockThreshold: 5,
      photo: input.photo.isEmpty ? null : input.photo,
      emoji: input.emoji.isEmpty ? null : input.emoji,
      createdAt: DateTime.now().toIso8601String(),
      lastStockUpdateAt: quantity > 0 ? DateTime.now().toIso8601String() : null,
      batches: quantity > 0
          ? [
              StockBatch(
                id: makeId(),
                quantity: quantity,
                expiryDate: input.expiryDate,
                receivedAt: DateTime.now().toIso8601String(),
              ),
            ]
          : <StockBatch>[],
      barcode: barcode,
      checkoutQuantity: quantity,
      catalogListed: true,
    );

    business.items.insert(0, saved);
    if (quantity > 0) _recordStockMovement(saved.id, quantity, 'IN', user);

    final hasCategory = business.categories.any(
      (category) => category.name == input.category,
    );
    if (!hasCategory) {
      business.categories.add(
        Category(id: makeId(), businessId: business.id, name: input.category),
      );
    }

    _appendAction(
      'PRODUCT_ADDED',
      '${saved.name} · ${saved.quantity} units${quantity > 0 ? ' · expires ${input.expiryDate}' : ''}',
      user,
    );
    await _persist();
    return saved;
  }

  @override
  Future<Product> editProduct(String productId, ProductInput input) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'product.edit')) {
      throw InventoryException("You don't have access to edit products.");
    }
    final business = activeBusiness();
    final name = input.name.trim();
    final price = input.price;

    if (name.isEmpty || !price.isFinite || price < 0 || price > 1000000) {
      throw InventoryException('Enter a product name and valid price.');
    }

    final duplicate = business.items.any(
      (item) =>
          item.id != productId &&
          item.name.trim().toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) {
      throw InventoryException('A product with this name already exists.');
    }
    final barcode = input.barcode.trim();
    if (barcode.isNotEmpty &&
        business.items.any(
          (item) =>
              item.id != productId &&
              [item.barcode, item.code ?? ''].any(
                (value) => value.trim().toLowerCase() == barcode.toLowerCase(),
              ),
        )) {
      throw InventoryException(
        'This barcode is already assigned to another product.',
      );
    }

    final index = business.items.indexWhere((item) => item.id == productId);
    if (index < 0) throw InventoryException('Product could not be found.');

    final existing = business.items[index];
    final updated = existing.copyWith(
      name: name,
      category: input.category,
      store: input.store,
      priceCents: (price * 100).round(),
      quantity: existing.quantity,
      photo: input.photo,
      emoji: input.emoji,
      barcode: barcode,
    );
    business.items[index] = updated;

    if (input.category.isNotEmpty) {
      final hasCategory = business.categories.any(
        (category) => category.name == input.category,
      );
      if (!hasCategory) {
        business.categories.add(
          Category(id: makeId(), businessId: business.id, name: input.category),
        );
      }
    }

    _appendAction('PRODUCT_EDITED', name, user);
    await _persist();
    return updated;
  }

  @override
  Future<void> addStock(
    String productId,
    int quantity,
    String expiryDate,
  ) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'stock.add')) {
      throw InventoryException("You don't have access to add stock.");
    }
    if (quantity < 1 || quantity > 100000) {
      throw InventoryException('Enter a whole quantity from 1 to 100,000.');
    }
    if (!_isValidExpiry(expiryDate))
      throw InventoryException('Choose a valid expiry date today or later.');
    final business = activeBusiness();
    final index = business.items.indexWhere((item) => item.id == productId);
    if (index < 0) throw InventoryException('Product could not be found.');

    final item = business.items[index];
    if (item.quantity + quantity > 100000) {
      throw InventoryException('Stock cannot exceed 100,000 units.');
    }

    final now = DateTime.now().toIso8601String();
    final batches = [
      ...item.activeBatches,
      StockBatch(
        id: makeId(),
        quantity: quantity,
        expiryDate: expiryDate,
        receivedAt: now,
      ),
    ];
    business.items[index] = item.copyWith(
      quantity: item.quantity + quantity,
      batches: batches,
      lastStockUpdateAt: now,
    );
    _recordStockMovement(item.id, quantity, 'IN', user);
    _appendAction(
      'STOCK_ADDED',
      '${item.name} · $quantity units · expires $expiryDate',
      user,
    );
    await _persist();
  }

  @override
  Future<void> adjustStock(
    String productId,
    int quantity,
    String direction,
  ) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'stock.adjust')) {
      throw InventoryException("You don't have access to adjust stock.");
    }
    if (quantity < 1 ||
        quantity > 100000 ||
        !['IN', 'OUT'].contains(direction)) {
      throw InventoryException('Enter a whole quantity from 1 to 100,000.');
    }
    final business = activeBusiness();
    final index = business.items.indexWhere((item) => item.id == productId);
    if (index < 0) throw InventoryException('Product could not be found.');
    final item = business.items[index];
    if (direction == 'OUT' && quantity > item.quantity) {
      throw InventoryException(
        'Only ${item.quantity} units of ${item.name} are available.',
      );
    }
    if (direction == 'IN' && item.quantity + quantity > 100000) {
      throw InventoryException('Stock cannot exceed 100,000 units.');
    }
    final now = DateTime.now().toIso8601String();
    final nextQuantity = direction == 'IN'
        ? item.quantity + quantity
        : item.quantity - quantity;
    final nextCheckoutQuantity = direction == 'OUT'
        ? (item.checkoutAvailableQuantity < nextQuantity
              ? item.checkoutAvailableQuantity
              : nextQuantity)
        : item.checkoutAvailableQuantity;
    final batches = direction == 'OUT'
        ? _consumeBatches(item, quantity)
        : [
            ...item.activeBatches,
            StockBatch(
              id: makeId(),
              quantity: quantity,
              expiryDate: '',
              receivedAt: now,
            ),
          ];
    business.items[index] = item.copyWith(
      quantity: direction == 'IN'
          ? item.quantity + quantity
          : item.quantity - quantity,
      checkoutQuantity: nextCheckoutQuantity,
      catalogListed: item.catalogListed && nextCheckoutQuantity > 0,
      batches: batches,
      lastStockUpdateAt: now,
    );
    _recordStockMovement(item.id, quantity, direction, user);
    _appendAction(
      direction == 'IN' ? 'STOCK_ADDED' : 'STOCK_DEDUCTED',
      '${item.name} · $quantity units',
      user,
    );
    await _persist();
  }

  @override
  Future<void> moveCatalogStock(
    String productId,
    int quantity,
    String direction,
  ) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'product.edit')) {
      throw InventoryException("You don't have access to move product stock.");
    }
    if (quantity < 1 ||
        quantity > 100000 ||
        !['TO_PRODUCTS', 'TO_INVENTORY'].contains(direction)) {
      throw InventoryException('Enter a whole quantity from 1 to 100,000.');
    }
    final business = activeBusiness();
    final index = business.items.indexWhere((item) => item.id == productId);
    if (index < 0) throw InventoryException('Product could not be found.');
    final item = business.items[index];
    final listed = item.checkoutAvailableQuantity;
    final inventory = item.quantity - listed;
    if (direction == 'TO_PRODUCTS' && quantity > inventory)
      throw InventoryException(
        'Only $inventory units are available in Inventory.',
      );
    if (direction == 'TO_INVENTORY' && quantity > listed)
      throw InventoryException('Only $listed units are available in Products.');
    final next = direction == 'TO_PRODUCTS'
        ? listed + quantity
        : listed - quantity;
    business.items[index] = item.copyWith(
      checkoutQuantity: next,
      catalogListed: next > 0,
    );
    _appendAction(
      direction == 'TO_PRODUCTS' ? 'MOVED_TO_PRODUCTS' : 'MOVED_TO_INVENTORY',
      '${item.name} · $quantity units',
      user,
    );
    await _persist();
  }

  @override
  Future<void> removeProducts(List<String> productIds) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'product.delete')) {
      throw InventoryException("You don't have access to remove products.");
    }
    final business = activeBusiness();
    final removed = business.items
        .where((item) => productIds.contains(item.id))
        .toList();
    business.items.removeWhere((item) => productIds.contains(item.id));

    for (final item in removed) {
      _appendAction('PRODUCT_DELETED', item.name, user);
    }
    await _persist();
  }

  // ------------------------------------------------------------------ sales

  @override
  Future<Sale> createSale(List<CartLine> lines) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'checkout.create')) {
      throw InventoryException("You don't have access to checkout.");
    }
    final business = activeBusiness();

    final resolved = <_ResolvedLine>[];
    for (final line in lines) {
      Product? item;
      for (final candidate in business.items) {
        if (candidate.id == line.id) {
          item = candidate;
          break;
        }
      }
      final qty = line.quantity;
      if (item == null || qty < 1) {
        throw InventoryException('Review the checkout quantities.');
      }
      if (qty > item.checkoutAvailableQuantity) {
        throw InventoryException(
          'Only ${item.checkoutAvailableQuantity} left of ${item.name} in checkout.',
        );
      }
      final unitPriceCents = item.priceCents;
      resolved.add(
        _ResolvedLine(
          item: item,
          qty: qty,
          unitPriceCents: unitPriceCents,
          subtotalCents: unitPriceCents * qty,
        ),
      );
    }

    if (resolved.isEmpty) {
      throw InventoryException('Add a product to the checkout first.');
    }

    for (final line in resolved) {
      final index = business.items.indexWhere(
        (item) => item.id == line.item.id,
      );
      if (index >= 0) {
        final current = business.items[index];
        final now = DateTime.now().toIso8601String();
        business.items[index] = current.copyWith(
          quantity: current.quantity - line.qty,
          checkoutQuantity: current.checkoutAvailableQuantity - line.qty,
          batches: _consumeBatches(current, line.qty),
          lastStockUpdateAt: now,
        );
      }
      _recordStockMovement(line.item.id, line.qty, 'OUT', user);
    }

    final totalCents = resolved.fold<int>(
      0,
      (sum, line) => sum + line.subtotalCents,
    );
    final sale = Sale(
      id: makeId(),
      businessId: business.id,
      userId: user.id,
      userName: user.name.isNotEmpty ? user.name : user.username,
      role: user.role,
      timestamp: DateTime.now().toIso8601String(),
      items: resolved
          .map(
            (line) => SaleItem(
              itemId: line.item.id,
              nameSnapshot: line.item.name,
              unitPriceCents: line.unitPriceCents,
              qty: line.qty,
              subtotalCents: line.subtotalCents,
              unitPriceSnapshot: line.unitPriceCents / 100,
              subtotal: line.subtotalCents / 100,
            ),
          )
          .toList(),
      totalCents: totalCents,
      total: totalCents / 100,
    );

    business.sales.add(sale);
    final detail = resolved
        .map((line) => '${line.item.name} × ${line.qty}')
        .join(', ');
    _appendAction('CHECKOUT', '$detail · ${moneyCents(totalCents)}', user);
    await _persist();
    return sale;
  }

  // ------------------------------------------------------------- businesses

  @override
  Future<Business> createBusiness(String name, String accent) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'business.add')) {
      throw InventoryException("You don't have access to add businesses.");
    }
    final cleanName = name.trim();
    if (cleanName.length < 2 || cleanName.length > 40) {
      throw InventoryException('Business names must be 2 to 40 characters.');
    }
    final duplicate = _data.businesses.values.any(
      (business) => business.name.toLowerCase() == cleanName.toLowerCase(),
    );
    if (duplicate) {
      throw InventoryException('That business name is already in use.');
    }

    var slug = cleanName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.isEmpty) slug = 'business';
    final id = '$slug-${makeId().substring(0, 6)}';

    final business = Business(
      id: id,
      name: cleanName,
      createdAt: DateTime.now().toIso8601String(),
      accent: accent,
      preferences: const BusinessPreferences(),
    );
    _data.businesses[id] = business;

    User? admin;
    for (final entry in _data.users) {
      if (entry.role == 'Admin') {
        admin = entry;
        break;
      }
    }
    if (admin != null && !admin.businessIds.contains(id)) {
      admin.businessIds.add(id);
    }

    _appendAction('BUSINESS_ADDED', cleanName, user, id);
    await _persist();
    return business;
  }

  @override
  Future<void> renameBusiness(String businessId, String name) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'business.rename')) {
      throw InventoryException("You don't have access to rename businesses.");
    }
    final business = _data.businesses[businessId];
    final cleanName = name.trim();
    if (business == null || cleanName.length < 2 || cleanName.length > 40) {
      throw InventoryException('Business names must be 2 to 40 characters.');
    }
    final duplicate = _data.businesses.values.any(
      (entry) =>
          entry.id != businessId &&
          entry.name.toLowerCase() == cleanName.toLowerCase(),
    );
    if (duplicate) {
      throw InventoryException('That business name is already in use.');
    }

    business.name = cleanName;
    _appendAction('BUSINESS_RENAMED', cleanName, user, businessId);
    await _persist();
  }

  // --------------------------------------------------------------- accounts

  @override
  Future<User> createStaffAccount(AccountInput input) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'account.create')) {
      throw InventoryException("You don't have access to create accounts.");
    }
    if (!RegExp(r'^[^\s]{3,20}$').hasMatch(input.username)) {
      throw InventoryException(
        'Username must be 3 to 20 characters with no spaces.',
      );
    }
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(input.email)) {
      throw InventoryException('Enter a valid email address.');
    }
    if (input.password.length < 8) {
      throw InventoryException('Password must be at least 8 characters.');
    }
    if (input.name.trim().isEmpty) {
      throw InventoryException("Enter the staff member's name.");
    }
    final usernameTaken = _data.users.any(
      (entry) => entry.username.toLowerCase() == input.username.toLowerCase(),
    );
    if (usernameTaken) {
      throw InventoryException('That username is already in use.');
    }
    final emailTaken = _data.users.any(
      (entry) => entry.email.toLowerCase() == input.email.toLowerCase(),
    );
    if (emailTaken) {
      throw InventoryException('That email address is already in use.');
    }
    if (input.businessIds.isEmpty ||
        input.businessIds.any((id) => !_data.businesses.containsKey(id))) {
      throw InventoryException(
        'Assign this staff account to at least one business.',
      );
    }

    final saved = User(
      id: makeId(),
      username: input.username,
      name: input.name.trim(),
      email: input.email,
      password: input.password,
      role: input.role == 'Manager' ? 'Manager' : 'Staff',
      active: true,
      businessIds: List<String>.of(input.businessIds),
    );
    _data.users.add(saved);
    _appendAction('ACCOUNT_CREATED', '${saved.username} · ${saved.role}', user);
    await _persist();
    return saved;
  }

  @override
  Future<void> setAccountActive(String accountId, bool active) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'account.manage')) {
      throw InventoryException("You don't have access to manage accounts.");
    }
    final index = _data.users.indexWhere(
      (entry) => entry.id == accountId && entry.role != 'Admin',
    );
    if (index < 0) throw InventoryException('Account could not be found.');

    _data.users[index].active = active;
    _appendAction(
      active ? 'ACCOUNT_ENABLED' : 'ACCOUNT_DISABLED',
      _data.users[index].username,
      user,
    );
    await _persist();
  }

  @override
  Future<void> resetStaffPassword(String accountId, String password) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'account.manage')) {
      throw InventoryException("You don't have access to reset passwords.");
    }
    if (password.length < 8) {
      throw InventoryException('Password must be at least 8 characters.');
    }
    final index = _data.users.indexWhere(
      (entry) => entry.id == accountId && entry.role != 'Admin',
    );
    if (index < 0) throw InventoryException('Account could not be found.');

    _data.users[index].password = password;
    _appendAction('PASSWORD_RESET', _data.users[index].username, user);
    await _persist();
  }

  // --------------------------------------------------------------- requests

  @override
  Future<StockRequest> submitRequest(StockRequestInput input) async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'request.create')) {
      throw InventoryException("You don't have access to create requests.");
    }
    final type = input.type;
    final details = input.details.trim();
    if (type.isEmpty || details.isEmpty) {
      throw InventoryException('Choose a request type and enter details.');
    }

    final display = user.name.isNotEmpty ? user.name : user.username;
    final request = StockRequest(
      id: makeId(),
      businessId: activeBusinessId,
      userId: user.id,
      userName: display,
      name: display,
      type: type,
      product: details,
      quantity: 1,
      status: 'pending',
      date: DateTime.now().toIso8601String(),
    );

    activeBusiness().requests.insert(0, request);
    _appendAction('STOCK_REQUESTED', '$type · $details', user);
    await _persist();
    return request;
  }

  @override
  Future<void> resolveRequest(String requestId, String status) async {
    final user = currentUser;
    if (user == null || !user.isAdmin && user.role != 'Manager') {
      throw InventoryException("You don't have access to resolve requests.");
    }
    final normalized = switch (status.toLowerCase()) {
      'approve' || 'approved' => 'approved',
      'deny' || 'denied' => 'denied',
      _ => '',
    };
    if (normalized.isEmpty) {
      throw InventoryException('Choose approve or deny.');
    }
    final business = activeBusiness();
    final index = business.requests.indexWhere(
      (request) => request.id == requestId,
    );
    if (index < 0) throw InventoryException('Request could not be found.');
    if (business.requests[index].status != 'pending') {
      throw InventoryException('This request was already handled.');
    }
    business.requests[index].status = normalized;
    business.requests[index].resolvedAt = DateTime.now().toUtc().toIso8601String();
    await _persist();
  }

  bool _pruneExpiredRequests() {
    final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 30));
    var changed = false;
    for (final business in _data.businesses.values) {
      final before = business.requests.length;
      business.requests.removeWhere((request) {
        if (request.status == 'pending') return false;
        final date = DateTime.tryParse(request.resolvedAt ?? '') ??
            DateTime.tryParse(request.date);
        return date != null && date.isBefore(cutoff);
      });
      if (business.requests.length != before) changed = true;
    }
    return changed;
  }

  // ------------------------------------------------------ profile/settings

  @override
  Future<void> saveProfile(Profile profile) async {
    _data.profile = profile;
    await _persist();
  }

  @override
  Future<void> savePreferences(
    String businessId,
    BusinessPreferences prefs,
  ) async {
    final business = _data.businesses[businessId];
    if (business == null)
      throw InventoryException('Business could not be found.');
    business.preferences = prefs;
    await _persist();
  }

  // ------------------------------------------------------------------ reset

  @override
  Future<void> resetDemoData() async {
    final user = currentUser;
    if (user == null || !Permissions.can(user.role, 'demo.reset')) {
      throw InventoryException("You don't have access to reset demo data.");
    }
    _data = seedData();
    _activeBusinessId = 'townmart';
    await _store.write(_activeBusinessKey, 'townmart');
    await _persist();
  }

  // --------------------------------------------------------------- internals

  bool _isValidExpiry(String value) {
    final expiry = DateTime.tryParse(value);
    if (expiry == null) return false;
    final today = DateTime.now();
    final date = DateTime(today.year, today.month, today.day);
    final expiryDay = DateTime(expiry.year, expiry.month, expiry.day);
    return !expiryDay.isBefore(date);
  }

  List<StockBatch> _consumeBatches(Product product, int quantity) {
    final batches = product.activeBatches.toList()
      ..sort((a, b) {
        if (a.expiryDate.isEmpty) return b.expiryDate.isEmpty ? 0 : 1;
        if (b.expiryDate.isEmpty) return -1;
        return a.expiryDate.compareTo(b.expiryDate);
      });
    var remaining = quantity;
    final updated = <StockBatch>[];
    for (final batch in batches) {
      final used = batch.quantity < remaining ? batch.quantity : remaining;
      remaining -= used;
      final left = batch.quantity - used;
      if (left > 0) {
        updated.add(
          StockBatch(
            id: batch.id,
            quantity: left,
            expiryDate: batch.expiryDate,
            receivedAt: batch.receivedAt,
          ),
        );
      }
    }
    return updated;
  }

  void _recordStockMovement(
    String itemId,
    int quantity,
    String direction,
    User? user,
  ) {
    final business = activeBusiness();
    final actor = user ?? currentUser;
    business.stockMovements.add(
      StockMovement(
        id: makeId(),
        businessId: business.id,
        itemId: itemId,
        direction: direction,
        quantity: quantity,
        userId: actor?.id ?? '',
        userName: actor == null
            ? ''
            : (actor.name.isNotEmpty ? actor.name : actor.username),
        role: actor?.role ?? '',
        timestamp: DateTime.now().toIso8601String(),
      ),
    );
  }

  void _appendAction(
    String action,
    String details,
    User? user, [
    String? businessId,
  ]) {
    var actor = user ?? currentUser;
    actor ??= _data.users.isNotEmpty ? _data.users.first : null;
    if (actor == null) return;

    final business =
        _data.businesses[businessId ?? _activeBusinessId] ??
        (_data.businesses.isNotEmpty ? activeBusiness() : null);
    if (business == null) return;

    business.history.insert(
      0,
      HistoryEntry(
        id: makeId(),
        businessId: business.id,
        userId: actor.id,
        userName: actor.name.isNotEmpty ? actor.name : actor.username,
        role: actor.role,
        action: action,
        details: details,
        timestamp: DateTime.now().toIso8601String(),
      ),
    );
  }

  Future<void> _persist() async {
    await _store.write(_stateKey, jsonEncode(_data.toJson()));
  }
}

class _ResolvedLine {
  _ResolvedLine({
    required this.item,
    required this.qty,
    required this.unitPriceCents,
    required this.subtotalCents,
  });

  final Product item;
  final int qty;
  final int unitPriceCents;
  final int subtotalCents;
}
