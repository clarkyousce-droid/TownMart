import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../state/app_state.dart';

/// Point-of-sale cart: choose products, set quantities, complete the sale.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final TextEditingController _search = TextEditingController();
  String _category = '';
  final _cart = <String, int>{};

  @override
  void initState() {
    super.initState();
    (context.read<AppState>().refreshProducts());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  AppState app() => context.watch<AppState>();

  List<Product> _products(AppState app) {
    final products = app.products
        .where((product) => product.catalogListed)
        .toList();
    final byId = {for (final p in products) p.id: p};
    for (final entry in _cart.entries.toList()) {
      final p = byId[entry.key];
      if (p == null) {
        _cart.remove(entry.key);
      } else if (p.quantity < 1) {
        _cart.remove(entry.key);
      } else {
        final clamped = entry.value.clamp(1, p.quantity).toInt();
        _cart[entry.key] = clamped;
      }
    }
    return products;
  }

  List<Product> _visible(List<Product> products) {
    final query = _search.text.trim().toLowerCase();
    return [
      for (final p in products)
        if ((query.isEmpty ||
                (p.name + ' ' + p.category).toLowerCase().contains(query)) &&
            (_category.isEmpty || p.category == _category))
          p,
    ];
  }

  List<Product> _cartProducts(List<Product> products) => [
    for (final entry in _cart.entries)
      products.firstWhere((p) => p.id == entry.key),
  ];

  int _availableCount(List<Product> products) =>
      products.where((p) => p.quantity > 0).length;

  void _addProduct(Product product) {
    setState(() {
      final line = _cart[product.id] ?? 0;
      if (line < product.quantity) _cart[product.id] = line + 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final products = _products(app);
    final visible = _visible(products);
    final available = _availableCount(products);
    final cartProducts = _cartProducts(products);
    final totalCents = [
      for (final p in cartProducts) p.priceCents * (_cart[p.id] ?? 0),
    ].fold<int>(0, (a, b) => a + b);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('POINT OF SALE', style: AppText.eyebrow),
          const SizedBox(height: 4),
          Text(
            'Checkouts',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500),
          ),
          Text(
            'Select products, set quantities, and complete the sale.',
            style: AppText.tiny,
          ),
          const SizedBox(height: 10),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Choose products', style: AppText.small),
                      const SizedBox(height: 8),
                      Text(
                        '$available ${available == 1 ? 'product available' : 'products available'}',
                        style: AppText.tiny,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: AppSearchField(
                              controller: _search,
                              hint: 'Search products',
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 100,
                            child: DropdownButtonFormField<String>(
                              value: _category,
                              items: [
                                const DropdownMenuItem<String>(
                                  value: null,
                                  child: Text(
                                    'All categories',
                                    style: AppText.tiny,
                                  ),
                                ),
                                for (final c in app.categories)
                                  DropdownMenuItem<String>(
                                    value: c,
                                    child: Text(c, style: AppText.tiny),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _category = v ?? ''),
                              style: AppText.tiny,
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: AppColors.selectFill,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(15),
                                  borderSide: const BorderSide(
                                    color: AppColors.fieldBorder,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(15),
                                  borderSide: const BorderSide(
                                    color: AppColors.orange,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (visible.isEmpty)
                        Text(
                          available > 0 ? 'No products match your search.' : 'All products are out of stock. Restock to continue.',
                          style: AppText.tiny,
                        ),
                      ...visible.map(
                        (product) => _Card(
                          product: product,
                          quantity: _cart[product.id] ?? 0,
                          onTap: () => _addProduct(product),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 280,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Current checkout', style: AppText.small),
                          if (_cart.isNotEmpty)
                            AppButton(
                              label: 'Clear',
                              variant: AppButtonVariant.soft,
                              onPressed: () => setState(() => _cart.clear()),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_cart.isEmpty)
                        Text(
                          'Select a product to add it to this checkout.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.detailInk,
                          ),
                        ),
                      ...cartProducts.map(
                        (p) => _CartItem(
                          product: p,
                          quantity: _cart[p.id] ?? 0,
                          onValueChange: (v) => setState(() => _cart[p.id] = v),
                          onRemove: () => setState(() => _cart.remove(p.id)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Total', style: AppText.small),
                          Text(
                            money(totalCents),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.priceInk,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      AppButton(
                        label: 'Complete checkout',
                        variant: AppButtonVariant.primary,
                        onPressed: () => _complete(app),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Completing checkout records the sale and deducts the purchased quantities from stock.',
                        style: AppText.tiny,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _complete(AppState app) async {
    if (_cart.isEmpty) return;
    final totalCents = [
      for (final p in _cartProducts(app.products))
        p.priceCents * (_cart[p.id] ?? 0),
    ].fold<int>(0, (a, b) => a + b);
    final error = await app.completeCheckout(_cart);
    if (error != null) {
      app.notify(error);
      return;
    }
    setState(() => _cart.clear());
    app.notify('Checkout complete · ${money(totalCents)} recorded.');
  }

  /// Quantity control for a cart line.
  Widget _Counter(
    Product p,
    int qty,
    ValueChanged<int> onValueChange,
    VoidCallback onRemove,
  ) {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.remove_rounded),
          onPressed: () {
            if (qty <= 1) {
              onRemove();
            } else {
              onValueChange(qty - 1);
            }
          },
        ),
        SizedBox(
          width: 40,
          child: TextField(
            controller: TextEditingController(text: '$qty'),
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            onSubmitted: (text) {
              final next = int.tryParse(text.trim());
              if (next == null || next < 1 || next > p.quantity) {
                app().notify('Enter a whole quantity from 1 to ${p.quantity}.');
                if (mounted) setState(() => _cart[p.id] = qty);
                return;
              }
              onValueChange(next);
            },
            decoration: InputDecoration(
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.add_rounded),
          onPressed: () => onValueChange(qty + 1),
        ),
      ],
    );
  }

  Widget _CartItem({
    required Product product,
    required int quantity,
    required ValueChanged<int> onValueChange,
    required VoidCallback onRemove,
  }) {
    final unitCents = product.priceCents;
    final lineTotal = unitCents * quantity;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.paper,
        border: Border.all(color: AppColors.cardBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      '${money(unitCents)} each · ${product.quantity} in stock',
                      style: AppText.tiny,
                    ),
                  ],
                ),
              ),
              Text(
                money(lineTotal),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _Counter(product, quantity, onValueChange, onRemove),
        ],
      ),
    );
  }

  Widget _Card({
    required Product product,
    required int quantity,
    required VoidCallback onTap,
  }) {
    final outOfStock = product.quantity < 1;
    final photo = product.photo.isNotEmpty
        ? Image.memory(
            base64Decode(product.photo.split(',').last),
            width: 40,
            height: 40,
            fit: BoxFit.cover,
          )
        : const Text(
            '▱',
            style: TextStyle(color: AppColors.codeInk, fontSize: 24),
          );
    return Opacity(
      opacity: outOfStock ? 0.5 : 1,
      child: InkWell(
        onTap: outOfStock ? null : onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          decoration: BoxDecoration(
            color: AppColors.paper,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Row(
            children: [
              Container(width: 40, height: 40, child: photo),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      '${product.category} · ${product.quantity} in stock',
                      style: AppText.tiny,
                    ),
                    Text(
                      money(product.priceCents),
                      style: const TextStyle(
                        color: AppColors.priceInk,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '＋ ${quantity > 0 ? '$quantity' : 'Add'}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.orangeDark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
