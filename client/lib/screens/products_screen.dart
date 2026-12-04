import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/expiry.dart';
import '../models/models.dart';
import '../state/app_state.dart';

/// Products table with metrics, filters, add/edit/stock dialogs and bulk
/// select/remove.
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final TextEditingController _search = TextEditingController();
  String _category = '';
  String _status = ''; // '' | 'active' | 'out'
  final Set<String> _selected = <String>{};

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

  List<Product> _visible(List<Product> products) {
    final query = _search.text.trim().toLowerCase();
    final isOut = (Product p) => p.quantity == 0;
    return [
      for (final p in products)
        if ((query.isEmpty ||
                (p.name + ' ' + p.category + ' ' + p.store)
                    .toLowerCase()
                    .contains(query)) &&
            (_category.isEmpty || p.category == _category) &&
            (_status.isEmpty || (_status == 'out' ? isOut(p) : !isOut(p))))
          p,
    ];
  }

  void _openAddDialog() {
    showDialog(
      context: context,
      builder: (context) => _ProductDialog(product: null),
    );
  }

  void _openEditDialog(Product product) {
    showDialog(
      context: context,
      builder: (context) => _ProductDialog(product: product),
    );
  }

  void _openAddStockDialog(Product p) {
    showDialog(
      context: context,
      builder: (context) => _StockDialog(product: p, direction: 'IN'),
    );
  }

  void _openSendOutDialog(Product p) {
    showDialog(
      context: context,
      builder: (context) => _StockDialog(product: p, direction: 'OUT'),
    );
  }

  void _showRemoveProductsDialog() {
    final chosen = _selected.toList();
    if (chosen.isEmpty) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove selected products?'),
        content: Text(
          'Remove ${chosen.length} product${chosen.length == 1 ? '' : 's'} '
          'from your inventory? This action cannot be undone.',
        ),
        actions: [
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.cancel,
            onPressed: () => Navigator.pop(context),
          ),
          AppButton(
            label: 'Remove products',
            variant: AppButtonVariant.solidRemove,
            onPressed: () {
              Navigator.pop(context);
              final s = app();
              (s.removeProducts(chosen).then((error) {
                if (error != null) {
                  s.notify(error);
                  return;
                }
                _selected.clear();
                s.notify(
                  '${chosen.length} product${chosen.length == 1 ? '' : 's'} removed.',
                );
              }));
            },
          ),
        ],
      ),
    );
  }

  // --- select-all --------------------------------------------------------------
  bool? _selectAllValue(List<Product> visible) {
    if (visible.isEmpty) return false;
    final selectedVisible = visible
        .where((p) => _selected.contains(p.id))
        .length;
    if (selectedVisible == 0) return false;
    return selectedVisible == visible.length ? true : null;
  }

  void _toggleSelectAll(List<Product> visible) {
    final select = _selectAllValue(visible) != true;
    setState(() {
      for (final p in visible) {
        if (select) {
          _selected.add(p.id);
        } else {
          _selected.remove(p.id);
        }
      }
    });
  }

  // --- build ---------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final products = app.products;
    final visible = _visible(products);
    final staffView = !app.isAdmin;
    final metrics = <({String label, String value, String caption})>[
      (
        label: 'Total Products',
        value: '${products.length}',
        caption: 'All products in inventory',
      ),
      (
        label: 'Active Products',
        value: products.where((p) => p.quantity > 0).length.toString(),
        caption: 'Available for sale',
      ),
      (
        label: 'Out of Stock',
        value: products.where((p) => p.quantity == 0).length.toString(),
        caption: 'Restock required',
      ),
      (
        label: 'Low Stock Products',
        value: products
            .where((p) => p.quantity > 0 && p.quantity <= p.lowStockThreshold)
            .length
            .toString(),
        caption: 'At or below the low stock reminder level',
      ),
    ];

    final ids = products.map((p) => p.id).toSet();
    _selected.removeWhere((id) => !ids.contains(id));

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('STORE CATALOG', style: AppText.eyebrow),
            const SizedBox(height: 4),
            const Text(
              'Products',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final m in metrics)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(m.label, style: AppText.tiny),
                          const SizedBox(height: 3),
                          Text(
                            m.value,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(m.caption, style: AppText.tiny),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppSearchField(
                    controller: _search,
                    hint: 'Product search',
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 110,
                  child: _Dropdown<String>(
                    items: app.categories,
                    value: _category,
                    hint: 'Categories',
                    onChanged: (v) => setState(() => _category = v ?? ''),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 100,
                  child: _Dropdown<String>(
                    items: ['Active', 'Out of stock'],
                    value: _status,
                    hint: 'Statuses',
                    onChanged: (v) => setState(() => _status = v ?? ''),
                  ),
                ),
                if (!staffView)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: AppButton(
                      label: 'Remove selected ${_selected.length}',
                      variant: AppButtonVariant.remove,
                      onPressed: _showRemoveProductsDialog,
                    ),
                  ),
                const SizedBox(width: 8),
                AppButton(
                  label: 'Add Product',
                  variant: AppButtonVariant.primary,
                  icon: Icons.add,
                  onPressed: _openAddDialog,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _HeaderRow(selectMode: !staffView),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No products match your search. Add a product above to get started.',
                  style: AppText.base,
                ),
              )
            else
              Column(
                children: [
                  for (final p in visible)
                    _Row(
                      product: p,
                      staffView: staffView,
                      selected: _selected.contains(p.id),
                      onToggle: () => setState(() {
                        if (_selected.contains(p.id)) {
                          _selected.remove(p.id);
                        } else {
                          _selected.add(p.id);
                        }
                      }),
                      onAddStock: p.quantity < 100000
                          ? () => _openAddStockDialog(p)
                          : null,
                      onSendOut: p.quantity > 0
                          ? () => _openSendOutDialog(p)
                          : null,
                      onEdit: () => _openEditDialog(p),
                    ),
                ],
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Checkbox(
                  value: _selectAllValue(visible),
                  tristate:
                      visible.isNotEmpty && _selectAllValue(visible) == null,
                  onChanged: (_) => _toggleSelectAll(visible),
                ),
                const Text('All visible products', style: AppText.small),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Add stock dialog (products.html `addStockDialog`).
class _StockDialog extends StatefulWidget {
  const _StockDialog({required this.product, required this.direction});
  final Product product;
  final String direction;
  @override
  State<_StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<_StockDialog> {
  int? quantity = 1;
  DateTime? expiryDate;

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final outgoing = widget.direction == 'OUT';
    final maxQuantity = outgoing ? p.quantity : 100000 - p.quantity;
    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: Text(
        '${outgoing ? 'Remove' : 'Put back'} stock · ${p.name}',
        style: AppText.dialogTitle,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            outgoing
                ? 'Available total stock: ${p.quantity} units'
                : 'Current quantity: ${p.quantity} units',
            style: AppText.tiny,
          ),
          const SizedBox(height: 10),
          if (!outgoing) ...[
            ExpiryDateField(
              value: expiryDate,
              label: 'Expiry date for this batch',
              onChanged: (date) => setState(() => expiryDate = date),
            ),
            const SizedBox(height: 10),
            const Text(
              'This restock is tracked separately from earlier stock.',
              style: AppText.tiny,
            ),
          ],
          if (!outgoing) const SizedBox(height: 10),
          TextField(
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: outgoing
                  ? 'Quantity to remove'
                  : 'Quantity to put back',
              helperText: 'Whole units, 1 to $maxQuantity',
            ),
            onChanged: (v) {
              final parsed = int.tryParse(v);
              quantity = parsed;
            },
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
          label: outgoing ? 'Confirm removal' : 'Put back quantity',
          variant: outgoing
              ? AppButtonVariant.remove
              : AppButtonVariant.primary,
          onPressed: () {
            final q = quantity ?? 0;
            final app = context.read<AppState>();
            if (q < 1 || q > maxQuantity) {
              app.notify('Enter a whole quantity from 1 to $maxQuantity.');
              return;
            }
            if (!outgoing && expiryDate == null) {
              app.notify('Choose an expiry date for this stock batch.');
              return;
            }
            Navigator.pop(context);
            (
              app
                  .adjustStock(
                    productId: p.id,
                    quantity: q,
                    direction: widget.direction,
                    expiryDate: expiryDate == null
                        ? ''
                        : formatExpiryDate(expiryDate!),
                  )
                  .then((error) {
                    if (error != null) {
                      app.notify(error);
                      return;
                    }
                    app.notify(
                      '${outgoing ? 'Removed' : 'Put back'} $q units of ${p.name}.',
                    );
                  }),
            );
          },
        ),
      ],
    );
  }
}

/// Add/Edit product dialog (products.html).
class _ProductDialog extends StatefulWidget {
  const _ProductDialog({required this.product});
  final Product? product;
  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _quantity = TextEditingController();
  String _category = '';
  String _store = '';
  String _photoData = '';
  String _photoError = '';
  String _message = '';
  DateTime? _expiryDate;
  late final String _title;
  var _editing = false;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _editing = product != null;
    _title = product == null ? 'Add Product' : 'Edit Product';
    if (product != null) {
      _name.text = product.name;
      _price.text = '${(product.priceCents ~/ 100).toStringAsFixed(2)}';
      _quantity.text = product.quantity.toString();
      _photoData = product.photo;
      _category = product.category;
      _store = product.store.isEmpty
          ? (context.read<AppState>().activeBusiness?.name ?? '')
          : product.store;
    } else {
      final app = context.read<AppState>();
      _category = app.categories.firstOrNull ?? '';
      _store = app.activeBusiness?.name ?? '';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {}

  void _submit() {
    final app = context.read<AppState>();
    final name = _name.text.trim();
    final category = _category;
    final store = _store;
    final price = double.tryParse(_price.text.trim());
    final quantity = int.tryParse(_quantity.text.trim());
    final bad =
        name.isEmpty ||
        category.isEmpty ||
        store.isEmpty ||
        quantity == null ||
        quantity < 0 ||
        price == null ||
        price.isNaN ||
        price.isInfinite ||
        price < 0;
    if (bad) return;
    if (quantity > 100000 || price > 1000000) {
      setState(
        () => _message = 'Use whole stock from 0 to 100,000 and a price from 0 to 1,000,000.',
      );
      return;
    }
    if (!_editing && quantity > 0 && _expiryDate == null) {
      setState(
        () => _message = 'Choose an expiry date for the starting stock.',
      );
      return;
    }
    if (_editing) {
      (app
          .editProduct(
            id: widget.product!.id,
            name: name,
            category: category,
            price: price,
            store: store,
            emoji: widget.product!.emoji,
            photo: _photoData,
          )
          .then((error) {
            if (!mounted) return;
            if (error != null) {
              setState(() => _message = error);
            } else {
              Navigator.pop(context);
            }
          }));
    } else {
      (app
          .createProduct(
            name: name,
            category: category,
            price: price,
            quantity: quantity,
            store: store,
            photo: _photoData,
            expiryDate: _expiryDate == null
                ? ''
                : formatExpiryDate(_expiryDate!),
          )
          .then((error) {
            if (!mounted) return;
            if (error != null) {
              setState(() => _message = error);
            } else {
              app.notify('Product added to inventory.');
              Navigator.pop(context);
            }
          }));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final category = _category;
    final categories = app.categories.contains(category)
        ? app.categories
        : [category, ...app.categories];
    final stores = app.activeBusiness == null
        ? [_store]
        : _store == app.activeBusiness!.name
        ? [_store]
        : [app.activeBusiness!.name, _store];
    return AlertDialog(
      backgroundColor: AppColors.paper,
      title: Text(_title, style: AppText.dialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  maxLength: 70,
                  decoration: const InputDecoration(
                    labelText: 'Product name',
                    hintText: 'e.g. Coffee beans',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: '+ Add photo',
                variant: AppButtonVariant.soft,
                onPressed: _pickPhoto,
              ),
            ],
          ),
          if (_photoData.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  base64Decode(_photoData.split(',').last),
                  fit: BoxFit.cover,
                  height: 96,
                ),
              ),
            ),
          if (_photoError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _photoError,
                style: const TextStyle(fontSize: 11, color: AppColors.red),
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: DropdownButtonFormField<String>(
              value: category.isEmpty ? null : category,
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('Choose category', style: AppText.tiny),
                ),
                for (final c in categories)
                  DropdownMenuItem<String>(
                    value: c,
                    child: Text(c, style: AppText.tiny),
                  ),
              ],
              onChanged: (v) => setState(() => _category = v ?? ''),
              style: AppText.tiny,
              decoration: const InputDecoration(labelText: 'Product category'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: DropdownButtonFormField<String>(
              value: _store.isEmpty ? null : _store,
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('Choose store', style: AppText.tiny),
                ),
                for (final s in stores)
                  DropdownMenuItem<String>(
                    value: s,
                    child: Text(s, style: AppText.tiny),
                  ),
              ],
              onChanged: (v) => setState(() => _store = v ?? ''),
              style: AppText.tiny,
              decoration: const InputDecoration(labelText: 'Product store'),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _quantity,
                  keyboardType: TextInputType.number,
                  enabled: !_editing,
                  decoration: InputDecoration(
                    labelText: _editing
                        ? 'Current quantity (use stock controls to change)'
                        : 'Starting quantity',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _price,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Price'),
                ),
              ),
            ],
          ),
          if (!_editing) ...[
            const SizedBox(height: 10),
            ExpiryDateField(
              value: _expiryDate,
              label: 'Expiry date for starting stock',
              onChanged: (date) => setState(() => _expiryDate = date),
            ),
          ],
          if (_message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _message,
                style: const TextStyle(fontSize: 11, color: AppColors.red),
              ),
            ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Reset',
          variant: AppButtonVariant.soft,
          onPressed: () {
            _name.clear();
            _price.clear();
            _quantity.clear();
          },
        ),
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.cancel,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: _editing ? 'Save changes' : 'Add product',
          onPressed: _submit,
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.product,
    required this.staffView,
    required this.selected,
    required this.onToggle,
    required this.onAddStock,
    required this.onSendOut,
    required this.onEdit,
  });

  final Product product;
  final bool staffView;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback? onAddStock;
  final VoidCallback? onSendOut;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (!staffView) Checkbox(value: selected, onChanged: (_) => onToggle()),
        SizedBox(
          width: 170,
          child: Row(
            children: [
              if (product.photo.isNotEmpty)
                SizedBox(
                  width: 26,
                  height: 26,
                  child: Image.memory(
                    base64Decode(product.photo.split(',').last),
                  ),
                )
              else
                const Text(
                  '▧',
                  style: TextStyle(fontSize: 20, color: AppColors.codeInk),
                ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  product.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          width: 110,
          child: Text(product.category, style: AppText.small),
        ),
        SizedBox(
          width: 70,
          child: Text(moneyOf(product.priceCents), style: AppText.small),
        ),
        SizedBox(
          width: 48,
          child: Text(product.quantity.toString(), style: AppText.small),
        ),
        SizedBox(
          width: 145,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nextExpiryLabel(product),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Updated ${stockAgeDays(product)?.toString() ?? '—'}d ago · ${product.activeBatches.length} batch(es)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
            ],
          ),
        ),
        SizedBox(width: 110, child: _StatusBadge(product: product)),
        Expanded(
          child: Row(
            children: [
              AppButton(label: '+ Add stock', onPressed: onAddStock),
              if (!staffView)
                AppButton(
                  label: '− Remove stock',
                  variant: AppButtonVariant.remove,
                  onPressed: onSendOut,
                ),
              if (!staffView) AppButton(label: 'Edit', onPressed: onEdit),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final out = product.quantity == 0;
    final low = !out && product.quantity <= product.lowStockThreshold;
    final (label, color) = out
        ? ('Out of stock', AppColors.red)
        : low
        ? ('Low stock', AppColors.stockLowInk)
        : ('Active', AppColors.stockOkInk);
    return Text(
      label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.selectMode});
  final bool selectMode;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (selectMode) const SizedBox(width: 40),
        Expanded(child: Text('Products', style: AppText.small)),
        Expanded(child: Text('Category', style: AppText.small)),
        Expanded(child: Text('Price', style: AppText.small)),
        Expanded(child: Text('Stock', style: AppText.small)),
        Expanded(child: Text('Status', style: AppText.small)),
        Expanded(child: Text('Action', style: AppText.small)),
      ],
    );
  }
}

class _Dropdown<T> extends StatelessWidget {
  const _Dropdown({
    required this.items,
    required this.value,
    required this.onChanged,
    this.hint = '',
  });

  final List<String> items;
  final String value;
  final ValueChanged<String?> onChanged;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value.isEmpty ? null : value,
      items: [
        if (hint.isNotEmpty)
          DropdownMenuItem<String>(
            value: null,
            child: Text(hint, style: AppText.tiny),
          ),
        for (final item in items)
          DropdownMenuItem<String>(
            value: item,
            child: Text(item, style: AppText.tiny),
          ),
      ],
      onChanged: onChanged,
      isExpanded: true,
      style: AppText.tiny,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: AppColors.selectFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: AppColors.fieldBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: AppColors.orange),
        ),
      ),
    );
  }
}
