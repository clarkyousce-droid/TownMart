import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../core/expiry.dart';
import '../../models/models.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';
import '../../widgets/photo_field.dart';

/// Product catalogue table with add / edit / add-stock / remove flows —
/// `products.html` + `initProducts()`.
class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _searchController = TextEditingController();

  String _query = '';
  String _category = '';
  String _status = '';
  final Set<String> _selected = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Product> _visible(List<Product> products) {
    final query = _query.trim().toLowerCase();
    return products
        .where((product) {
          final haystack =
              '${product.name} ${product.category} ${product.store}'
                  .toLowerCase();
          final isOut = product.quantity == 0;
          return (query.isEmpty || haystack.contains(query)) &&
              (_category.isEmpty || product.category == _category) &&
              (_status.isEmpty || (_status == 'out' ? isOut : !isOut));
        })
        .toList(growable: false);
  }

  void _toggle(String id, bool selected) {
    setState(() {
      if (selected) {
        _selected.add(id);
      } else {
        _selected.remove(id);
      }
    });
  }

  Future<void> _openForm({Product? product}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => ProductDialog(product: product),
    );
    if (saved != true || !mounted) return;
    showAppToast(
      context,
      product == null ? 'Product added to inventory.' : 'Product updated.',
    );
  }

  Future<void> _addStock(Product product) async {
    final added = await showDialog<int>(
      context: context,
      builder: (context) => AddStockDialog(product: product),
    );
    if (added == null || !mounted) return;
    showAppToast(context, '$added units added to ${product.name}.');
  }

  Future<void> _confirmRemove(List<Product> products) async {
    if (_selected.isEmpty) return;
    final chosen = products
        .where((product) => _selected.contains(product.id))
        .length;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove selected products?'),
        content: Text(
          'Remove $chosen ${chosen == 1 ? 'product from' : 'products from'} '
          'your inventory? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Remove products',
              style: TextStyle(color: Color(0xFFd72f2f)),
            ),
          ),
        ],
      ),
    );
    if (proceed != true || !mounted) return;

    final controller = AppScope.of(context);
    final error = await controller.run(
      () => controller.repo.removeProducts(_selected.toList()),
    );
    if (!mounted) return;
    if (error != null) {
      showAppToast(context, error);
      return;
    }
    setState(_selected.clear);
    showAppToast(
      context,
      '$chosen ${chosen == 1 ? 'product removed.' : 'products removed.'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final business = controller.activeBusiness;
    final products = controller.repo.products(business.id);
    final prefs = controller.repo.preferences(business.id);
    final visible = _visible(products);

    _selected.removeWhere((id) => !products.any((p) => p.id == id));

    final total = products.length;
    final active = products.where((p) => p.quantity > 0).length;
    final out = products.where((p) => p.quantity == 0).length;
    final low = products
        .where(
          (p) =>
              p.quantity > 0 &&
              p.quantity <= (p.lowStockThreshold ?? prefs.lowStockThreshold),
        )
        .length;

    final allSelected =
        visible.isNotEmpty && visible.every((p) => _selected.contains(p.id));
    final someSelected = visible.any((p) => _selected.contains(p.id));

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 45),
          child: Column(
            children: [
              _overviewCard(total: total, active: active, out: out, low: low),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0xFFe5dacd)),
                  boxShadow: const [
                    BoxShadow(color: Color(0x08372a19), blurRadius: 25),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tools(),
                      const SizedBox(height: 14),
                      if (visible.isEmpty)
                        EmptyState(
                          title: 'No products match your search.',
                          message: 'Add a product above to get started.',
                          icon: Icons.inventory_2_outlined,
                          compact: true,
                        )
                      else
                        _table(
                          visible: visible,
                          prefs: prefs,
                          allSelected: allSelected,
                          someSelected: someSelected,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------- overview

  Widget _overviewCard({
    required int total,
    required int active,
    required int out,
    required int low,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFe5dacd)),
        boxShadow: const [BoxShadow(color: Color(0x08372a19), blurRadius: 25)],
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 13),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFeee9e2))),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Eyebrow('Store catalog'),
                      SizedBox(height: 4),
                      Text(
                        'Products',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                AppButton(
                  label: '＋ Add Product',
                  variant: AppButtonVariant.primary,
                  onPressed: () => _openForm(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 640;
              final metrics = [
                ('Total Products', '$total', 'All products in inventory'),
                ('Active Products', '$active', 'Available for sale'),
                ('Out of Stock', '$out', 'Restock required'),
                (
                  'Low Stock Products',
                  '$low',
                  'At or below the low stock reminder level',
                ),
              ];
              if (narrow) {
                return Column(
                  children: [
                    for (final metric in metrics)
                      _metric(metric.$1, metric.$2, metric.$3, border: true),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < metrics.length; i++)
                    Expanded(
                      child: _metric(
                        metrics[i].$1,
                        metrics[i].$2,
                        metrics[i].$3,
                        border: i != metrics.length - 1,
                        first: i == 0,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _metric(
    String label,
    String value,
    String caption, {
    required bool border,
    bool first = false,
  }) {
    return Container(
      padding: EdgeInsets.fromLTRB(first ? 0 : 14, 14, 14, 3),
      decoration: BoxDecoration(
        border: border
            ? const Border(right: BorderSide(color: Color(0xFFeee9e2)))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10, color: Color(0xFF697064)),
          ),
          const SizedBox(height: 5),
          Text(value, style: const TextStyle(fontSize: 25, height: 1.1)),
          const SizedBox(height: 4),
          Text(
            caption,
            style: const TextStyle(fontSize: 9, color: Color(0xFF9a938a)),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- tools

  Widget _tools() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SearchControl(
          controller: _searchController,
          hint: 'Product search',
          onChanged: (value) => setState(() => _query = value),
        ),
        PillSelect<String>(
          value: _category.isEmpty ? null : _category,
          width: 110,
          items: [
            const DropdownMenuItem(value: '', child: Text('Categories')),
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
        PillSelect<String>(
          value: _status.isEmpty ? null : _status,
          width: 118,
          items: const [
            DropdownMenuItem(value: '', child: Text('Statuses')),
            DropdownMenuItem(value: 'active', child: Text('Active')),
            DropdownMenuItem(value: 'out', child: Text('Out of stock')),
          ],
          onChanged: (value) => setState(() => _status = value ?? ''),
        ),
        AppButton(
          label: 'Remove selected ${_selected.length}',
          variant: AppButtonVariant.remove,
          onPressed: _selected.isEmpty ? null : () => _confirmRemoveAll(),
        ),
      ],
    );
  }

  Future<void> _confirmRemoveAll() async {
    final controller = AppScope.of(context);
    final products = controller.repo.products(controller.activeBusiness.id);
    await _confirmRemove(products);
  }

  // ----------------------------------------------------------------- table

  Widget _table({
    required List<Product> visible,
    required BusinessPreferences prefs,
    required bool allSelected,
    required bool someSelected,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: MediaQuery.sizeOf(context).width < 760 ? 640 : 0,
        ),
        child: DataTable(
          headingRowHeight: 38,
          dataRowMinHeight: 46,
          dataRowMaxHeight: 100,
          columnSpacing: 26,
          horizontalMargin: 12,
          showCheckboxColumn: false,
          columns: [
            const DataColumn(label: SizedBox(width: 18)),
            const DataColumn(label: Text('Products')),
            const DataColumn(label: Text('Category')),
            const DataColumn(label: Text('Price')),
            const DataColumn(label: Text('Stock')),
            const DataColumn(label: Text('Expiry / age')),
            const DataColumn(label: Text('Status')),
            const DataColumn(label: Text('Action')),
          ],
          rows: [
            for (final product in visible)
              DataRow(
                selected: _selected.contains(product.id),
                cells: [
                  DataCell(
                    AppCheckbox(
                      value: _selected.contains(product.id),
                      onChanged: (value) => _toggle(product.id, value ?? false),
                    ),
                  ),
                  DataCell(_nameCell(product)),
                  DataCell(
                    Text(
                      product.category,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  DataCell(
                    Text(
                      moneyCents(product.priceCents),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  DataCell(
                    Text(
                      '${product.quantity}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  DataCell(
                    SizedBox(
                      width: 150,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nextExpiryLabel(product),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Stock updated ${stockAgeDays(product)?.toString() ?? '—'}d ago · ${product.activeBatches.length} batch(es)',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  DataCell(
                    stockStatusBadge(
                      product.quantity,
                      product.lowStockThreshold ?? prefs.lowStockThreshold,
                    ),
                  ),
                  DataCell(
                    Wrap(
                      spacing: 5,
                      runSpacing: 4,
                      children: [
                        AppButton(
                          label: '＋ Add stock',
                          onPressed: () => _addStock(product),
                        ),
                        AppButton(
                          label: 'Edit',
                          onPressed: () => _openForm(product: product),
                        ),
                        if (product.quantity >
                            product.checkoutAvailableQuantity)
                          AppButton(
                            label: 'Move to Products',
                            onPressed: () =>
                                _moveCatalogStock(product, 'TO_PRODUCTS'),
                          ),
                        if (product.checkoutAvailableQuantity > 0)
                          AppButton(
                            label: 'Move to Inventory',
                            onPressed: () =>
                                _moveCatalogStock(product, 'TO_INVENTORY'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _moveCatalogStock(Product product, String direction) async {
    final available = direction == 'TO_PRODUCTS'
        ? product.quantity - product.checkoutAvailableQuantity
        : product.checkoutAvailableQuantity;
    final field = TextEditingController(text: available.toString());
    final quantity = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          direction == 'TO_PRODUCTS' ? 'Move to Products' : 'Move to Inventory',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${product.name} · $available units available'),
            TextField(
              controller: field,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Quantity'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, int.tryParse(field.text)),
            child: const Text('Move'),
          ),
        ],
      ),
    );
    field.dispose();
    if (quantity == null || !mounted) return;
    final c = AppScope.of(context);
    final error = await c.run(
      () => c.repo.moveCatalogStock(product.id, quantity, direction),
    );
    if (mounted) showAppToast(context, error ?? 'Stock moved successfully.');
  }

  Widget _nameCell(Product product) {
    final provider = photoProvider(product.photo);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(
            color: Color(0xFFf3ede4),
            shape: BoxShape.circle,
          ),
          child: provider == null
              ? const Center(
                  child: Text(
                    '▱',
                    style: TextStyle(fontSize: 14, color: Color(0xFFb98a5c)),
                  ),
                )
              : Image(image: provider, fit: BoxFit.cover),
        ),
        const SizedBox(width: 8),
        Text(
          product.name,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ add / edit

class ProductDialog extends StatefulWidget {
  const ProductDialog({super.key, this.product});

  final Product? product;

  @override
  State<ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<ProductDialog> {
  late final TextEditingController _name;
  late final TextEditingController _quantity;
  late final TextEditingController _price;
  String _category = '';
  DateTime? _expiryDate;
  String _photo = '';
  String? _message;
  bool _saving = false;

  bool get _editing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _name = TextEditingController(text: product?.name ?? '');
    _quantity = TextEditingController(text: '${product?.quantity ?? 0}');
    _price = TextEditingController(
      text: product == null
          ? ''
          : (product.priceCents / 100).toStringAsFixed(2),
    );
    _category = product?.category ?? '';
    _photo = product?.photo ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final quantity = int.tryParse(_quantity.text.trim()) ?? -1;
    final price = double.tryParse(_price.text.trim()) ?? -1;
    final store = AppScope.of(context).activeBusiness.name;

    if (_name.text.trim().isEmpty ||
        _category.isEmpty ||
        quantity < 0 ||
        price < 0) {
      setState(() => _message = null);
      return;
    }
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

    setState(() => _saving = true);
    final controller = AppScope.of(context);
    final input = ProductInput(
      name: _name.text.trim(),
      category: _category,
      store: store,
      quantity: quantity,
      price: price,
      photo: _photo,
      emoji: widget.product?.emoji ?? '',
      expiryDate: _expiryDate == null ? '' : formatExpiryDate(_expiryDate!),
    );
    final error = await controller.run(
      () => _editing
          ? controller.repo.editProduct(widget.product!.id, input)
          : controller.repo.addProduct(input),
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _message = error;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final business = AppScope.of(context).activeBusiness;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Eyebrow('Store catalog'),
                          const SizedBox(height: 4),
                          Text(
                            _editing ? 'Edit Product' : 'Add Product',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Text(
                        '×',
                        style: TextStyle(fontSize: 22, color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final fields = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _label('Product name'),
                        TextField(
                          controller: _name,
                          maxLength: 70,
                          decoration: const InputDecoration(
                            hintText: 'e.g. Coffee beans',
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 12),
                        _label('Product category'),
                        PillSelect<String>(
                          value: _category.isEmpty ? null : _category,
                          height: 40,
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('Choose category'),
                            ),
                            for (final category in const [
                              'Food',
                              'Drinks',
                              'Grocery',
                              'Household',
                              'Personal care',
                              'Other',
                            ])
                              DropdownMenuItem(
                                value: category,
                                child: Text(category),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _category = value ?? ''),
                        ),
                        const SizedBox(height: 12),
                        _label('Product store'),
                        Container(
                          height: 40,
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFefeeec),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: const Color(0xFFbdbdbb)),
                          ),
                          child: Text(
                            business.name,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF666666),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _label('Starting quantity'),
                                  TextField(
                                    controller: _quantity,
                                    readOnly: _editing,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      hintText: '0',
                                      helperText: 'Stock changes use the stock actions.',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _label('Price'),
                                  TextField(
                                    controller: _price,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      hintText: '0.00',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (!_editing) ...[
                          const SizedBox(height: 12),
                          ExpiryDateField(
                            value: _expiryDate,
                            label: 'Expiry date for starting stock',
                            onChanged: (date) =>
                                setState(() => _expiryDate = date),
                          ),
                        ],
                      ],
                    );

                    if (constraints.maxWidth < 520) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: PhotoField(
                              dataUrl: _photo,
                              onChanged: (value) =>
                                  setState(() => _photo = value ?? ''),
                            ),
                          ),
                          const SizedBox(height: 16),
                          fields,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PhotoField(
                          dataUrl: _photo,
                          onChanged: (value) =>
                              setState(() => _photo = value ?? ''),
                        ),
                        const SizedBox(width: 20),
                        Expanded(child: fields),
                      ],
                    );
                  },
                ),
                if (_message != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _message!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFb52d28),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    AppButton(
                      label: 'Reset',
                      onPressed: () {
                        setState(() {
                          _name.clear();
                          _quantity.text = '0';
                          _price.clear();
                          _category = '';
                          _photo = '';
                          _message = null;
                        });
                      },
                    ),
                    AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.cancel,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    AppButton(
                      label: _saving
                          ? 'Saving…'
                          : (_editing ? 'Save changes' : 'Add product'),
                      variant: AppButtonVariant.primary,
                      onPressed: _saving ? null : _submit,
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

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Text(
      text,
      style: const TextStyle(fontSize: 10, color: Color(0xFF716c67)),
    ),
  );
}

// -------------------------------------------------------------- add stock

class AddStockDialog extends StatefulWidget {
  const AddStockDialog({super.key, required this.product});

  final Product product;

  @override
  State<AddStockDialog> createState() => _AddStockDialogState();
}

class _AddStockDialogState extends State<AddStockDialog> {
  final _controller = TextEditingController(text: '1');
  DateTime? _expiryDate;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final quantity = int.tryParse(_controller.text.trim()) ?? 0;
    if (_expiryDate == null) {
      showAppToast(context, 'Choose an expiry date for this stock batch.');
      return;
    }
    setState(() => _saving = true);
    final controller = AppScope.of(context);
    final error = await controller.run(
      () => controller.repo.addStock(
        widget.product.id,
        quantity,
        formatExpiryDate(_expiryDate!),
      ),
    );
    if (!mounted) return;
    if (error != null) {
      setState(() => _saving = false);
      showAppToast(context, error);
      return;
    }
    Navigator.of(context).pop(quantity);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Eyebrow('Stock management'),
                        SizedBox(height: 4),
                        Text(
                          'Add stock',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Text(
                      '×',
                      style: TextStyle(fontSize: 22, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Add stock · ${widget.product.name}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Current quantity: ${widget.product.quantity} units',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              ExpiryDateField(
                value: _expiryDate,
                label: 'Expiry date for this stock batch',
                onChanged: (date) => setState(() => _expiryDate = date),
              ),
              const SizedBox(height: 8),
              const Text(
                'Each restock stays separate so its expiry is easy to check.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              const Text(
                'Quantity to add',
                style: TextStyle(fontSize: 10, color: Color(0xFF716c67)),
              ),
              const SizedBox(height: 5),
              TextField(
                controller: _controller,
                keyboardType: TextInputType.number,
                autofocus: true,
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  AppButton(
                    label: 'Cancel',
                    variant: AppButtonVariant.cancel,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  AppButton(
                    label: _saving ? 'Adding…' : 'Add quantity',
                    variant: AppButtonVariant.primary,
                    onPressed: _saving ? null : _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
