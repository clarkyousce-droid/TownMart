import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../data/repository.dart';
import '../../models/models.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';

/// The in-progress checkout, kept outside any single screen so the header's
/// "switching businesses clears the checkout" guard can see it (the web app
/// kept the same value on `window.inventoryCartCount`).
class CheckoutCart extends ChangeNotifier {
  final Map<String, int> quantities = <String, int>{};

  int get lineCount => quantities.length;
  int get unitCount =>
      quantities.values.fold<int>(0, (sum, quantity) => sum + quantity);
  bool get isEmpty => quantities.isEmpty;

  void changed() => notifyListeners();

  void clear() {
    if (quantities.isEmpty) return;
    quantities.clear();
    notifyListeners();
  }
}

/// Shared across admin and staff shells.
final CheckoutCart checkoutCart = CheckoutCart();

/// Point of sale — `checkout.html` + `initCheckout()`.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, this.onQrCheckout});

  /// "QR Checkout" link back to the dashboard (admin only).
  final VoidCallback? onQrCheckout;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String _category = '';
  bool _submitting = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _add(Product product) {
    final current = checkoutCart.quantities[product.id] ?? 0;
    if (current >= product.checkoutAvailableQuantity) return;
    checkoutCart.quantities[product.id] = current + 1;
    checkoutCart.changed();
  }

  void _decrement(Product product) {
    final current = checkoutCart.quantities[product.id] ?? 0;
    if (current <= 1) {
      checkoutCart.quantities.remove(product.id);
    } else {
      checkoutCart.quantities[product.id] = current - 1;
    }
    checkoutCart.changed();
  }

  void _increment(Product product) {
    final current = checkoutCart.quantities[product.id] ?? 0;
    if (current >= product.checkoutAvailableQuantity) return;
    checkoutCart.quantities[product.id] = current + 1;
    checkoutCart.changed();
  }

  void _setQuantity(Product product, String raw) {
    final next = int.tryParse(raw.trim());
    if (next == null || next < 1 || next > product.checkoutAvailableQuantity) {
      showAppToast(
        context,
        'Enter a whole quantity from 1 to ${product.checkoutAvailableQuantity}.',
      );
      checkoutCart.changed();
      return;
    }
    checkoutCart.quantities[product.id] = next;
    checkoutCart.changed();
  }

  Future<void> _complete() async {
    if (_submitting || checkoutCart.isEmpty) return;
    setState(() => _submitting = true);

    final controller = AppScope.of(context);
    final lines = [
      for (final entry in checkoutCart.quantities.entries)
        CartLine(id: entry.key, quantity: entry.value),
    ];
    try {
      final sale = await controller.repo.createSale(lines);
      if (!mounted) return;
      setState(() => _submitting = false);
      checkoutCart.clear();
      showAppToast(
        context,
        'Checkout complete · ${moneyCents(sale.totalCents)} recorded.',
      );
    } on InventoryException catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showAppToast(context, error.message);
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showAppToast(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final business = controller.activeBusiness;
    final products = controller.repo.products(business.id);
    final available = products
        .where((p) => p.checkoutAvailableQuantity > 0)
        .length;

    final query = _query.trim().toLowerCase();
    final visible = products
        .where((product) {
          final haystack = '${product.name} ${product.category}'.toLowerCase();
          if (product.checkoutAvailableQuantity < 1) return false;
          return (query.isEmpty || haystack.contains(query)) &&
              (_category.isEmpty || product.category == _category);
        })
        .toList(growable: false);

    return ListenableBuilder(
      listenable: checkoutCart,
      builder: (context, _) {
        _prune(products);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1060),
            child: Padding(
              padding: const EdgeInsets.only(top: 28, bottom: 45),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _heading(),
                  const SizedBox(height: 17),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final stacked = constraints.maxWidth < 780;
                      final productsPanel = _productsPanel(
                        visible: visible,
                        available: available,
                      );
                      final cartPanel = _cartPanel(products);
                      if (stacked) {
                        return Column(
                          children: [
                            productsPanel,
                            const SizedBox(height: 15),
                            cartPanel,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 145, child: productsPanel),
                          const SizedBox(width: 15),
                          Expanded(flex: 80, child: cartPanel),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Drops lines whose product vanished or sold out, exactly like `renderCart`.
  void _prune(List<Product> products) {
    checkoutCart.quantities.removeWhere((id, quantity) {
      final live = products.any(
        (p) => p.id == id && p.checkoutAvailableQuantity > 0,
      );
      return !live || quantity < 1;
    });
  }

  // -------------------------------------------------------------- heading

  Widget _heading() {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 14,
      runSpacing: 12,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Eyebrow('Point of sale'),
            SizedBox(height: 5),
            Text(
              'Checkouts',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: Color(0xFF4f4c44),
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Select products, set quantities, and complete the sale.',
              style: TextStyle(fontSize: 11, color: Color(0xFF7b776f)),
            ),
          ],
        ),
        if (widget.onQrCheckout != null)
          AppButton(label: 'QR Checkout', onPressed: widget.onQrCheckout),
      ],
    );
  }

  // --------------------------------------------------------- products panel

  Widget _productsPanel({
    required List<Product> visible,
    required int available,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFe2c7aa)),
        boxShadow: const [BoxShadow(color: Color(0x08372a19), blurRadius: 22)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Choose products',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4f463d),
                  ),
                ),
              ),
              Text(
                '$available ${available == 1 ? 'product' : 'products'} available',
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SearchControl(
                controller: _searchController,
                hint: 'Search products',
                onChanged: (value) => setState(() => _query = value),
              ),
              PillSelect<String>(
                value: _category.isEmpty ? null : _category,
                width: 132,
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('All categories'),
                  ),
                  for (final category in const [
                    'Food',
                    'Drinks',
                    'Grocery',
                    'Household',
                    'Personal care',
                    'Other',
                  ])
                    DropdownMenuItem(value: category, child: Text(category)),
                ],
                onChanged: (value) => setState(() => _category = value ?? ''),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Text(
                available > 0
                    ? 'No products match your search.'
                    : 'All products are out of stock. Restock to continue.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 520 ? 3 : 2;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    mainAxisExtent: 168,
                  ),
                  itemCount: visible.length,
                  itemBuilder: (context, index) => _productCard(visible[index]),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _productCard(Product product) {
    final outOfStock = product.checkoutAvailableQuantity < 1;
    final inCart = checkoutCart.quantities[product.id] ?? 0;
    return Opacity(
      opacity: outOfStock ? 0.5 : 1,
      child: Material(
        color: outOfStock ? const Color(0xFFf4f1ec) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: outOfStock ? null : () => _add(product),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFeadfce)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: const Color(0xFFf7f3ed),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: _photo(product),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${product.category} · ${product.checkoutAvailableQuantity} in stock',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9, color: AppColors.muted),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        moneyCents(product.priceCents),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF63452f),
                        ),
                      ),
                    ),
                    Text(
                      inCart > 0 ? '＋ $inCart' : '＋ Add',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.orangeDark,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _photo(Product product) {
    final provider = photoProvider(product.photo);
    if (provider != null) {
      return Image(
        image: provider,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    }
    if (product.emoji != null && product.emoji!.isNotEmpty) {
      return Center(
        child: Text(product.emoji!, style: const TextStyle(fontSize: 26)),
      );
    }
    return _placeholder();
  }

  Widget _placeholder() => const Center(
    child: Text('▱', style: TextStyle(fontSize: 30, color: Color(0xFFcf8a4b))),
  );

  // ------------------------------------------------------------ cart panel

  Widget _cartPanel(List<Product> products) {
    final total = checkoutCart.quantities.entries.fold<int>(0, (sum, entry) {
      Product? match;
      for (final product in products) {
        if (product.id == entry.key) {
          match = product;
          break;
        }
      }
      if (match == null) return sum;
      return sum + match.priceCents * entry.value;
    });
    final units = checkoutCart.unitCount;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFe2c7aa)),
        boxShadow: const [BoxShadow(color: Color(0x08372a19), blurRadius: 22)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Current checkout',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4f463d),
                  ),
                ),
              ),
              InkWell(
                onTap: checkoutCart.isEmpty ? null : checkoutCart.clear,
                child: const Text(
                  'Clear',
                  style: TextStyle(fontSize: 11, color: AppColors.orangeDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (checkoutCart.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Select a product to add it to this checkout.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            )
          else
            for (final entry in checkoutCart.quantities.entries)
              _cartRow(products, entry.key, entry.value),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFfaf6ef),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Text('Total', style: TextStyle(fontSize: 12)),
                const Spacer(),
                Text(
                  moneyCents(total),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 36,
            child: AppButton(
              label: _submitting ? 'Completing…' : 'Complete checkout',
              variant: AppButtonVariant.primary,
              expanded: true,
              height: 36,
              fontSize: 11,
              onPressed: units == 0 || _submitting ? null : _complete,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Completing checkout records the sale and deducts the purchased '
            'quantities from stock.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _cartRow(List<Product> products, String id, int quantity) {
    Product? match;
    for (final product in products) {
      if (product.id == id) {
        match = product;
        break;
      }
    }
    if (match == null) return const SizedBox.shrink();
    final product = match;
    final lineTotal = product.priceCents * quantity;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFf0ebe3))),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 100,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${moneyCents(product.priceCents)} each · '
                  '${product.checkoutAvailableQuantity} in checkout',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _quantityControls(product, quantity),
          const SizedBox(width: 8),
          SizedBox(
            width: 66,
            child: Text(
              moneyCents(lineTotal),
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quantityControls(Product product, int quantity) {
    return Row(
      children: [
        _stepButton(
          '−',
          'Decrease ${product.name} quantity',
          () => _decrement(product),
        ),
        SizedBox(
          width: 46,
          height: 26,
          child: TextFormField(
            initialValue: '$quantity',
            key: ValueKey('${product.id}-$quantity'),
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 11),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 6),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(6)),
                borderSide: BorderSide(color: Color(0xFFd8d2c8)),
              ),
            ),
            onFieldSubmitted: (value) => _setQuantity(product, value),
          ),
        ),
        _stepButton(
          '+',
          'Increase ${product.name} quantity',
          quantity >= product.checkoutAvailableQuantity
              ? null
              : () => _increment(product),
        ),
      ],
    );
  }

  Widget _stepButton(String label, String semantic, VoidCallback? onTap) {
    return SizedBox(
      width: 26,
      height: 26,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Material(
          color: const Color(0xFFf1efe9),
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: Center(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
