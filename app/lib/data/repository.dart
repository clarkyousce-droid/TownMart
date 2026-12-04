import '../models/models.dart';

/// Thrown by repository operations for validation, permission, and not-found
/// failures. The message is user-facing and matches the original web copy.
class InventoryException implements Exception {
  InventoryException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Role-based permissions, ported from the `permissions` map in `app.js`.
class Permissions {
  Permissions._();

  static const staffActions = <String>{
    'dashboard.view',
    'product.add',
    'checkout.create',
    'stock.add',
    'stock.adjust',
    'request.create',
  };

  /// Admins hold `*`; Staff and Manager share the same limited set.
  static bool can(String? role, String action) {
    if (role == null || role.isEmpty) return false;
    if (role == 'Admin') return true;
    return staffActions.contains(action);
  }
}

/// Values captured by the add/edit product form.
class ProductInput {
  const ProductInput({
    required this.name,
    required this.category,
    this.store = '',
    this.quantity = 0,
    this.price = 0,
    this.photo = '',
    this.emoji = '',
    this.barcode = '',
    this.expiryDate = '',
  });

  final String name;
  final String category;
  final String store;
  final int quantity;
  final double price;
  final String photo;
  final String emoji;
  final String barcode;
  final String expiryDate;
}

/// Values captured by the create-account dialog.
class AccountInput {
  const AccountInput({
    required this.name,
    required this.username,
    required this.email,
    required this.password,
    this.role = 'Staff',
    required this.businessIds,
  });

  final String name;
  final String username;
  final String email;
  final String password;
  final String role;
  final List<String> businessIds;
}

/// One line of a checkout cart.
class CartLine {
  const CartLine({required this.id, required this.quantity});

  final String id;
  final int quantity;
}

/// Values captured by the staff request form.
class StockRequestInput {
  const StockRequestInput({required this.type, required this.details});

  final String type;
  final String details;
}

/// Persistence + domain operations.
///
/// This interface is the swap point described in the README: `LocalRepository`
/// implements everything against on-device storage, while `ApiRepository`
/// implements the same surface as HTTP calls so the UI never has to change.
abstract class InventoryRepository {
  // ---------------------------------------------------------------- lifecycle
  /// Loads persisted state (seeded on first run) and restores the session.
  Future<void> initialize();

  // ------------------------------------------------------------------ session
  User? get currentUser;
  String get activeBusinessId;
  Future<User> login({
    required String username,
    required String password,
    required String role,
  });
  Future<void> logout();
  Future<void> setActiveBusiness(String businessId);

  // -------------------------------------------------------------------- reads
  AppData get data;
  List<Business> businesses();
  Business activeBusiness();
  List<Product> products(String businessId);
  List<HistoryEntry> history(String businessId);
  List<Sale> sales(String businessId);
  List<StockRequest> requests(String businessId);
  List<User> accounts();
  Profile profile();
  BusinessPreferences preferences(String businessId);

  // ---------------------------------------------------------------- products
  Future<Product> addProduct(ProductInput input);
  Future<Product> editProduct(String productId, ProductInput input);
  Future<void> addStock(String productId, int quantity, String expiryDate);
  Future<void> adjustStock(String productId, int quantity, String direction);
  Future<void> moveCatalogStock(
    String productId,
    int quantity,
    String direction,
  );
  Future<void> removeProducts(List<String> productIds);

  // ------------------------------------------------------------------ sales
  Future<Sale> createSale(List<CartLine> lines);

  // -------------------------------------------------------------- businesses
  Future<Business> createBusiness(String name, String accent);
  Future<void> renameBusiness(String businessId, String name);

  // ---------------------------------------------------------------- accounts
  Future<User> createStaffAccount(AccountInput input);
  Future<void> setAccountActive(String accountId, bool active);
  Future<void> resetStaffPassword(String accountId, String password);

  // --------------------------------------------------------------- requests
  Future<StockRequest> submitRequest(StockRequestInput input);
  Future<void> resolveRequest(String requestId, String status);

  // ---------------------------------------------------- profile & settings
  Future<void> saveProfile(Profile profile);
  Future<void> savePreferences(String businessId, BusinessPreferences prefs);

  // ------------------------------------------------------------------- reset
  Future<void> resetDemoData();
}
