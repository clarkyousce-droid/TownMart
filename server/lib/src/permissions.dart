/// Role permissions, ported verbatim from the browser prototype.
///
/// `Admin` holds `*`. `Staff` and `Manager` share the same allow-list in the
/// original, which means only admins may edit or delete products, manage
/// accounts, rename businesses, or reset demo data.
const Map<String, List<String>> permissions = {
  'Admin': ['*'],
  'Staff': [
    'dashboard.view',
    'product.add',
    'product.publish',
    'checkout.create',
    'stock.add',
    'request.create',
  ],
  'Manager': [
    'dashboard.view',
    'product.add',
    'product.publish',
    'checkout.create',
    'stock.add',
    'request.create',
  ],
};

bool can(String? role, String action) {
  final rules = permissions[role ?? ''] ?? const <String>[];
  return rules.contains('*') || rules.contains(action);
}

const List<String> seedCategories = [
  'Food',
  'Drinks',
  'Grocery',
  'Household',
  'Personal care',
  'Other',
];
