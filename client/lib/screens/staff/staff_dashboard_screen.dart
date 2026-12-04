import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/expiry.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';

/// Staff inventory grid.
class StaffDashboardScreen extends StatefulWidget {
  const StaffDashboardScreen({super.key});

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  final TextEditingController _search = TextEditingController();
  String _category = '';

  @override
  void initState() {
    super.initState();
    unawaited(context.read<AppState>().refreshProducts());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  AppState app() => context.watch<AppState>();

  List<Product> _filtered(List<Product> products) {
    final query = _search.text.trim().toLowerCase();
    return [
      for (final p in products)
        if ((query.isEmpty ||
                (p.name + ' ' + p.category).toLowerCase().contains(query)) &&
            (_category.isEmpty || p.category == _category))
          p,
    ];
  }

  bool _isLow(Product p) => p.quantity <= 5;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final products = _filtered(app.products);
    final total = app.products.fold<int>(0, (s, p) => s + p.quantity);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('STAFF STOCK VIEW', style: AppText.eyebrow),
          const SizedBox(height: 4),
          Text('Inventory', style: AppText.pageTitle),
          const SizedBox(height: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$total',
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text('Units in stock', style: AppText.tiny),
              const SizedBox(height: 8),
              Text(
                app.products.isEmpty
                    ? 'Inventory will appear here when products are added.'
                    : 'Low stock items are marked on their cards.',
                style: AppText.tiny,
              ),
            ],
          ),
          const SizedBox(height: 14),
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
                width: 120,
                child: DropdownButtonFormField<String>(
                  value: _category,
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('Category', style: AppText.tiny),
                    ),
                    for (final c in app.categories)
                      DropdownMenuItem<String>(
                        value: c,
                        child: Text(c, style: AppText.tiny),
                      ),
                  ],
                  onChanged: (v) => setState(() => _category = v ?? ''),
                  style: AppText.tiny,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.selectFill,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(
                        color: AppColors.fieldBorder,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(color: AppColors.orange),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: 'Add product',
                variant: AppButtonVariant.primary,
                onPressed: _showAddProductDialog,
              ),
              const SizedBox(width: 8),
              AppButton(
                label: 'Multi-select',
                variant: AppButtonVariant.soft,
                onPressed: _showMultiSelectDialog,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (app.products.isEmpty)
            Column(
              children: [
                Text('No products available', style: AppText.small),
                Text(
                  'Products added to inventory will appear here. Select products to review a deduction.',
                  style: AppText.tiny,
                ),
              ],
            )
          else if (products.isEmpty)
            Text('No matching products', style: AppText.small)
          else
            ...products.map(
              (p) => _Card(
                product: p,
                onIndividual: p.quantity > 0
                    ? () => _showIndividualDeduction(p)
                    : null,
                onReturn: p.quantity < 100000
                    ? () => _showIndividualDeduction(p, direction: 'IN')
                    : null,
                onPublish: p.catalogListed ? null : () => _publishProduct(p),
              ),
            ),
          const SizedBox(height: 10),
          Text(
            'Staff view • Stock changes are checked and recorded.',
            style: AppText.micro,
          ),
        ],
      ),
    );
  }

  Future<void> _publishProduct(Product product) async {
    final error = await context.read<AppState>().publishProduct(product.id);
    if (!mounted) return;
    context.read<AppState>().notify(
      error ?? '${product.name} is now available in checkout.',
    );
  }

  Widget _Card({
    required Product product,
    required VoidCallback? onIndividual,
    required VoidCallback? onReturn,
    VoidCallback? onPublish,
  }) {
    final low = _isLow(product);
    final p = product;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.paper,
        border: Border.all(color: AppColors.cardBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Text(
            p.emoji.isEmpty ? '▧' : p.emoji,
            style: const TextStyle(fontSize: 24),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
                Text(
                  '${p.category} · ${money(p.priceCents)}',
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.detailInk,
                  ),
                ),
                Text(
                  p.quantity == 0 ? 'Out of stock' : '${p.quantity} in stock',
                  style: TextStyle(
                    fontSize: 14,
                    color: low ? AppColors.stockLowInk : AppColors.ink,
                    fontWeight: low ? FontWeight.w600 : null,
                  ),
                ),
                Text(
                  nextExpiryLabel(p),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF87501e),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Stock updated ${stockAgeDays(p)?.toString() ?? '—'}d ago · ${p.activeBatches.length} batch(es)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.detailInk,
                  ),
                ),
              ],
            ),
          ),
          if (onPublish != null)
            TextButton(
              onPressed: onPublish,
              child: const Text('Add to Products'),
            ),
          IconButton(
            tooltip: 'Remove stock',
            onPressed: onIndividual,
            icon: const Icon(
              Icons.remove_circle_outline,
              color: AppColors.red,
              size: 20,
            ),
          ),
          IconButton(
            tooltip: 'Put stock back',
            onPressed: onReturn,
            icon: const Icon(
              Icons.add_circle_outline,
              color: AppColors.green,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  // --- add product ----------------------------------------------------------
  void _showAddProductDialog() {
    showDialog(
      context: context,
      builder: (c) => _AddProductDialog(app: app()),
    );
  }

  void _submitAddProduct({
    required BuildContext context,
    required String name,
    required String category,
    required double price,
    required int quantity,
    required String emoji,
    required String expiryDate,
  }) {
    final app = context.read<AppState>();
    final nameTrim = name.trim();
    if (nameTrim.isEmpty ||
        nameTrim.length > 70 ||
        price.isNaN ||
        price < 0 ||
        price > 1000000 ||
        quantity < 0 ||
        quantity > 100000 ||
        category.isEmpty ||
        (quantity > 0 &&
            (expiryDays(expiryDate) == null || expiryDays(expiryDate)! < 0))) {
      app.notify(
        'Enter a product name, a valid price, and whole stock from 0 to 100,000.',
      );
      return;
    }
    Navigator.pop(context);
    unawaited(
      app
          .createProduct(
            name: nameTrim,
            category: category,
            price: price,
            quantity: quantity,
            store: app.activeBusiness?.name ?? '',
            emoji: emoji.trim(),
            expiryDate: expiryDate,
          )
          .then((error) {
            if (error != null)
              app.notify(error);
            else
              app.notify('Product added.');
          }),
    );
  }

  // --- individual deduction ---------------------------------------------------
  void _showIndividualDeduction(Product product, {String direction = 'OUT'}) {
    showDialog(
      context: context,
      builder: (c) =>
          _IndividualDeductionDialog(product: product, direction: direction),
    );
  }

  void _showDeductionConfirm(
    Product product,
    int qty,
    String direction, {
    String expiryDate = '',
  }) {
    showDialog(
      context: context,
      builder: (c) => _DeductionConfirmDialog(
        product: product,
        quantity: qty,
        direction: direction,
        expiryDate: expiryDate,
      ),
    );
  }

  // --- multi-select ------------------------------------------------------------
  void _showMultiSelectDialog() {
    showDialog(
      context: context,
      builder: (c) => _MultiSelectDialog(app: app()),
    );
  }
}

/// Add product dialog.
class _AddProductDialog extends StatefulWidget {
  const _AddProductDialog({required this.app});
  final AppState app;
  @override
  State<_AddProductDialog> createState() => _AddProductDialogState();
}

class _AddProductDialogState extends State<_AddProductDialog> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _stock = TextEditingController();
  final _emoji = TextEditingController();
  String _category = '';
  String _message = '';
  DateTime? _expiryDate;

  @override
  void initState() {
    super.initState();
    _category = widget.app.categories.isEmpty
        ? ''
        : widget.app.categories.first;
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _stock.dispose();
    _emoji.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = context
        .findAncestorStateOfType<_StaffDashboardScreenState>();
    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: const Text('Add product', style: AppText.dialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _name,
            maxLength: 70,
            decoration: const InputDecoration(
              labelText: 'Product name',
              hintText: 'e.g. Coffee beans',
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: DropdownButtonFormField<String>(
              value: _category,
              items: [
                const DropdownMenuItem<String>(
                  value: null,
                  child: Text('Choose category', style: AppText.tiny),
                ),
                for (final c in widget.app.categories)
                  DropdownMenuItem<String>(
                    value: c,
                    child: Text(c, style: AppText.tiny),
                  ),
              ],
              onChanged: (v) => setState(() => _category = v ?? ''),
              style: AppText.tiny,
              decoration: const InputDecoration(labelText: 'Category'),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Price (PHP)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _stock,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Starting stock',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ExpiryDateField(
            value: _expiryDate,
            label: 'Expiry date for starting stock',
            onChanged: (date) => setState(() => _expiryDate = date),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _emoji,
            maxLength: 4,
            decoration: const InputDecoration(
              labelText: 'Optional emoji',
              hintText: 'e.g. ☕',
            ),
          ),
          if (_message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _message,
                style: const TextStyle(fontSize: 11, color: AppColors.red),
              ),
            ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.cancel,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Add product',
          onPressed: () {
            final price = double.tryParse(_price.text.trim()) ?? double.nan;
            final stock = int.tryParse(_stock.text.trim());
            if (_name.text.trim().isEmpty ||
                price.isNaN ||
                price < 0 ||
                price > 1000000 ||
                stock == null ||
                stock < 0 ||
                stock > 100000 ||
                _category.isEmpty) {
              setState(
                () => _message = 'Enter a product name, a valid price, and whole stock from 0 to 100,000.',
              );
              return;
            }
            if (stock > 0 && _expiryDate == null) {
              setState(
                () =>
                    _message = 'Choose an expiry date for the starting stock.',
              );
              return;
            }
            screen?._submitAddProduct(
              context: context,
              name: _name.text,
              category: _category,
              price: price,
              quantity: stock,
              emoji: _emoji.text,
              expiryDate: _expiryDate == null
                  ? ''
                  : formatExpiryDate(_expiryDate!),
            );
          },
        ),
      ],
    );
  }
}

/// Individual deduction dialog.
class _IndividualDeductionDialog extends StatefulWidget {
  const _IndividualDeductionDialog({
    required this.product,
    required this.direction,
  });
  final Product product;

  final String direction;

  @override
  State<_IndividualDeductionDialog> createState() =>
      _IndividualDeductionDialogState();
}

class _IndividualDeductionDialogState
    extends State<_IndividualDeductionDialog> {
  final _quantity = TextEditingController(text: '1');
  String _message = '';
  DateTime? _expiryDate;

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = context
        .findAncestorStateOfType<_StaffDashboardScreenState>();
    final product = widget.product;
    final outgoing = widget.direction == 'OUT';
    final maxQuantity = outgoing ? product.quantity : 100000 - product.quantity;
    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: Text(
        outgoing ? 'Remove stock' : 'Put stock back',
        style: AppText.dialogTitle,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Category: ${product.category}', style: AppText.tiny),
          Text(
            outgoing
                ? 'Available total stock: ${product.quantity}'
                : 'Current stock: ${product.quantity} · room for $maxQuantity more',
            style: AppText.tiny,
          ),
          if (!outgoing) ...[
            const SizedBox(height: 8),
            ExpiryDateField(
              value: _expiryDate,
              label: 'Expiry date for this stock batch',
              onChanged: (date) => setState(() => _expiryDate = date),
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: _quantity,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: outgoing
                  ? 'Quantity to remove'
                  : 'Quantity to put back',
              helperText: 'Whole units, 1 to $maxQuantity',
            ),
          ),
          if (_message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _message,
                style: const TextStyle(fontSize: 11, color: AppColors.red),
              ),
            ),
          const SizedBox(height: 12),
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.cancel,
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(height: 6),
          AppButton(
            label: 'Review quantity',
            variant: outgoing
                ? AppButtonVariant.remove
                : AppButtonVariant.primary,
            onPressed: () {
              final quantity = int.tryParse(_quantity.text.trim());
              if (quantity == null || quantity < 1 || quantity > maxQuantity) {
                setState(
                  () => _message =
                      'Enter a whole quantity from 1 to $maxQuantity.',
                );
                return;
              }
              if (!outgoing && _expiryDate == null) {
                setState(
                  () =>
                      _message = 'Choose an expiry date for this stock batch.',
                );
                return;
              }
              screen?._showDeductionConfirm(
                product,
                quantity,
                widget.direction,
                expiryDate: _expiryDate == null
                    ? ''
                    : formatExpiryDate(_expiryDate!),
              );
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

/// Confirmation dialog.
class _DeductionConfirmDialog extends StatelessWidget {
  const _DeductionConfirmDialog({
    required this.product,
    required this.quantity,
    required this.direction,
    this.expiryDate = '',
  });
  final Product product;
  final int quantity;
  final String direction;
  final String expiryDate;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: Text(
        direction == 'OUT' ? 'Confirm stock removal?' : 'Confirm stock return?',
        style: AppText.dialogTitle,
      ),
      content: Text(
        '${product.name} · $quantity units\n${direction == 'OUT' ? 'This reduces total stock.' : 'This increases total stock.'}',
      ),
      actions: [
        AppButton(
          label: 'Go back',
          variant: AppButtonVariant.cancel,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: direction == 'OUT' ? 'Confirm removal' : 'Confirm return',
          variant: direction == 'OUT'
              ? AppButtonVariant.solidRemove
              : AppButtonVariant.primary,
          onPressed: () {
            Navigator.pop(context);
            final app = context.read<AppState>();
            unawaited(
              app
                  .adjustStock(
                    productId: product.id,
                    quantity: quantity,
                    direction: direction,
                    expiryDate: expiryDate,
                  )
                  .then((error) {
                    if (error != null)
                      app.notify(error);
                    else
                      app.notify(
                        '${direction == 'OUT' ? 'Removed' : 'Put back'} $quantity units of ${product.name}.',
                      );
                  }),
            );
          },
        ),
      ],
    );
  }
}

/// Multi-select modal.
class _MultiSelectDialog extends StatefulWidget {
  const _MultiSelectDialog({required this.app});
  final AppState app;
  @override
  State<_MultiSelectDialog> createState() => _MultiSelectDialogState();
}

class _MultiSelectDialogState extends State<_MultiSelectDialog> {
  final _search = TextEditingController();
  String _category = '';
  final Map<String, int> _quantities = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int qty(Product p) => _quantities[p.id] ?? 0;

  void _confirm() {
    Navigator.pop(context);
    final app = context.read<AppState>();
    for (final entry in _quantities.entries) {
      if (entry.value > 0) {
        final p = app.products.firstWhere((x) => x.id == entry.key);
        unawaited(
          app
              .adjustStock(
                productId: p.id,
                quantity: entry.value,
                direction: 'OUT',
              )
              .then((error) {
                if (error != null) app.notify(error);
              }),
        );
      }
    }
    app.notify('Deduction completed.');
  }

  Widget _Chip(String label, {required bool active}) {
    return InkWell(
      onTap: () => setState(() => _category = active ? '' : label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? AppColors.orange : AppColors.line,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : AppColors.softButtonInk,
            fontWeight: FontWeight.w600,
            fontSize: 10,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final query = _search.text.trim().toLowerCase();
    final visible = [
      for (final p in app.products)
        if ((_category.isEmpty || p.category == _category) &&
            (query.isEmpty || p.name.toLowerCase().contains(query)))
          p,
    ];
    final totalQty = _quantities.values.fold<int>(0, (s, v) => s + v);
    final totalPrice = [
      for (final p in visible)
        if (qty(p) > 0) p.priceCents * qty(p),
    ].fold<int>(0, (a, b) => a + b);

    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: const Text('Multi-Select', style: AppText.dialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _search,
            decoration: const InputDecoration(
              hintText: 'Search',
              labelText: 'Search products',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _Chip('All products', active: _category == ''),
              for (final c in app.categories)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: _Chip(c, active: _category == c),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final p in visible)
            ListTile(
              dense: true,
              leading: Text(
                p.emoji.isEmpty ? '▧' : p.emoji,
                style: const TextStyle(fontSize: 20),
              ),
              title: Text(p.name, style: AppText.small),
              subtitle: Text('${money(p.priceCents)} available ${p.quantity}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, size: 20),
                    onPressed: qty(p) == 0
                        ? null
                        : () => setState(() => _quantities[p.id] = qty(p) - 1),
                  ),
                  Text(qty(p).toString()),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, size: 20),
                    onPressed: qty(p) >= p.quantity
                        ? null
                        : () => setState(() => _quantities[p.id] = qty(p) + 1),
                  ),
                ],
              ),
            ),
          if (visible.isEmpty)
            Text('No products available', style: AppText.tiny),
          const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Total price', style: AppText.small),
              Text(
                money(totalPrice),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                totalQty == 0 ? 'No products selected' : '$totalQty selected',
                style: AppText.tiny,
              ),
            ],
          ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.cancel,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Confirm',
          variant: AppButtonVariant.primary,
          onPressed: _confirm,
        ),
      ],
    );
  }
}
