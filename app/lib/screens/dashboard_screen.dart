import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/expiry.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';
import '../shell/admin_shell.dart';

/// Inventory overview — `dashboard.html` + `initInventory()` in `app.js`.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.onNavigate});

  final void Function(AdminPage) onNavigate;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _searchController = TextEditingController();

  String _query = '';
  String _category = '';
  bool _selectMode = false;
  final Set<String> _selected = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSelectMode() {
    setState(() {
      _selectMode = !_selectMode;
      if (!_selectMode) _selected.clear();
    });
  }

  Future<void> _confirmRemove(List<Product> products) async {
    if (_selected.isEmpty) return;
    final chosen = products.where((item) => _selected.contains(item.id)).length;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Remove ${chosen == 1 ? '1 product' : '$chosen products'}?',
        ),
        content: Text(
          'Remove $chosen ${chosen == 1 ? 'product' : 'products'} from this '
          "browser’s demo inventory?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Remove',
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
    setState(() {
      _selected.clear();
      _selectMode = false;
    });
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

    final query = _query.trim().toLowerCase();
    final visible = products
        .where((item) {
          final haystack = '${item.name} ${item.category} ${item.store}'
              .toLowerCase();
          return (query.isEmpty || haystack.contains(query)) &&
              (_category.isEmpty || item.category == _category);
        })
        .toList(growable: false);

    final totalUnits = products.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = _contentWidth(constraints.maxWidth);
        return Center(
          child: SizedBox(
            width: width,
            child: Padding(
              padding: const EdgeInsets.only(top: 38),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(38, 34, 38, 26),
                decoration: BoxDecoration(
                  color: AppColors.content,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _overview(totalUnits: totalUnits, products: products),
                    const SizedBox(height: 8),
                    _titleRow(products, visible),
                    if (_selectMode) ...[
                      const SizedBox(height: 12),
                      _selectionTools(),
                    ],
                    if (products.isEmpty)
                      _emptyInventory()
                    else if (visible.isEmpty)
                      _noMatches()
                    else
                      _grid(visible, products, prefs),
                    const SizedBox(height: 14),
                    const _Footer(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  double _contentWidth(double available) {
    final raw = available * 0.94;
    return raw > 940 ? 940.0 : raw;
  }

  // ------------------------------------------------------------- overview

  Widget _overview({required int totalUnits, required List<Product> products}) {
    final controller = AppScope.of(context);
    final products = controller.repo
        .products(controller.activeBusiness.id)
        .take(4)
        .toList();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 43,
          child: Container(
            height: 126,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
            decoration: BoxDecoration(
              color: AppColors.statSurface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(color: Color(0x88ffffff), offset: Offset(0, 1)),
              ],
            ),
            child: Row(
              children: [
                Text(
                  '$totalUnits',
                  style: const TextStyle(
                    fontSize: 45,
                    color: Color(0xFF666666),
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const SizedBox(width: 16),
                const Text(
                  'Units\nin stock',
                  style: TextStyle(fontSize: 13, color: Color(0xFF807c76)),
                ),
                const Spacer(),
                _stockBars(products),
              ],
            ),
          ),
        ),
        const SizedBox(width: 28),
        Expanded(flex: 57, child: _expiryNotice(products)),
      ],
    );
  }

  Widget _stockBars(List<Product> products) {
    final maxStock = products.fold<int>(
      0,
      (max, item) => item.quantity > max ? item.quantity : max,
    );
    return Container(
      height: 61,
      padding: const EdgeInsets.only(left: 11),
      margin: const EdgeInsets.only(left: 8),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0xFFaaaaaa))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Container(
                width: 15,
                height: _barHeight(products, i, maxStock),
                decoration: const BoxDecoration(
                  color: Color(0xFFd77810),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  double _barHeight(List<Product> products, int index, int maxStock) {
    if (index >= products.length) return 0;
    final quantity = products[index].quantity;
    if (maxStock <= 0 || quantity <= 0) return 0;
    final value = (quantity / maxStock) * 57;
    return value < 6 ? 6 : value;
  }

  Widget _expiryNotice(List<Product> products) {
    final expiring = expiringBatches(products);
    final needsCheck = productsNeedingExpiryCheck(products);
    final hasAlerts = expiring.isNotEmpty || needsCheck.isNotEmpty;
    final lines = <String>[
      for (final entry in expiring.take(2))
        '${entry.product.name} · ${entry.days < 0
            ? 'expired'
            : entry.days == 0
            ? 'today'
            : '${entry.days}d'} · ${entry.batch.expiryDate}',
      if (expiring.length > 2) '+${expiring.length - 2} more nearing expiry',
      if (needsCheck.isNotEmpty)
        'Check expiry: ${needsCheck.take(3).map((product) => product.name).join(', ')}${needsCheck.length > 3 ? ', +${needsCheck.length - 3} more' : ''}',
    ];
    return Container(
      constraints: const BoxConstraints(minHeight: 94, maxHeight: 150),
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFd7d7d6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFb7b7b5)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: hasAlerts
                  ? const Color(0xFFfff0df)
                  : const Color(0xFFedf1e5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              hasAlerts ? '!' : '✓',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: hasAlerts ? const Color(0xFFc75338) : AppColors.green,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expiring.isNotEmpty
                      ? 'Products nearing expiry'
                      : needsCheck.isNotEmpty
                      ? 'Products to check for expiry'
                      : 'Expiry watch is clear',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  lines.isEmpty
                      ? 'No active stock is nearing expiry or missing an expiry date.'
                      : lines.join('\n'),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    height: 1.35,
                    color: Color(0xFF807c76),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ title row

  Widget _titleRow(List<Product> products, List<Product> visible) {
    return Container(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 13),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFb7b7b6))),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        runSpacing: 12,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('QR Checkout Option'),
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'QRCheckoutOption',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(width: 5),
                  Container(
                    constraints: const BoxConstraints(minWidth: 24),
                    height: 24,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFeee6d9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${products.length}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF806348),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchControl(
                controller: _searchController,
                hint: 'Search inventory',
                onChanged: (value) => setState(() => _query = value),
              ),
              PillSelect<String>(
                value: _category.isEmpty ? null : _category,
                width: 104,
                items: [
                  const DropdownMenuItem<String>(
                    value: '',
                    child: Text('Category'),
                  ),
                  for (final category in const [
                    'Food',
                    'Drinks',
                    'Grocery',
                    'Household',
                    'Personal care',
                    'Other',
                  ])
                    DropdownMenuItem<String>(
                      value: category,
                      child: Text(category),
                    ),
                ],
                onChanged: (value) => setState(() => _category = value ?? ''),
              ),
              AppButton(
                label: _selectMode ? 'Done selecting' : 'Select items',
                onPressed: _toggleSelectMode,
              ),
              AppButton(
                label: 'Remove ${_selected.length}',
                variant: AppButtonVariant.remove,
                onPressed: _selected.isEmpty
                    ? null
                    : () => _confirmRemove(products),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------- selection tools

  Widget _selectionTools() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFfffaf4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFeadac8)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [],
      ),
    );
  }

  // ---------------------------------------------------------------- empty

  Widget _emptyInventory() {
    return Padding(
      padding: const EdgeInsets.only(top: 38, bottom: 25),
      child: Column(
        children: [
          const EmptyShelf(),
          const SizedBox(height: 12),
          const Text(
            'No products yet',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 5),
          const Text(
            'Products will appear here after you add them to your inventory.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Color(0xFF777777)),
          ),
          const SizedBox(height: 13),
          AppButton(
            label: '＋ Go to Products',
            variant: AppButtonVariant.primary,
            fontSize: 11,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            onPressed: () => widget.onNavigate(AdminPage.products),
          ),
        ],
      ),
    );
  }

  Widget _noMatches() {
    return const Padding(
      padding: EdgeInsets.only(top: 38, bottom: 25),
      child: EmptyState(
        title: 'No matching products',
        message: 'Try another search or category.',
        icon: Icons.search_off_outlined,
      ),
    );
  }

  // ----------------------------------------------------------------- grid

  Widget _grid(
    List<Product> visible,
    List<Product> all,
    BusinessPreferences prefs,
  ) {
    final compact = prefs.compactCards;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _columnCount(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: compact ? 250 : 290,
        ),
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final product = visible[index];
          final code =
              product.code ??
              'TM-${(all.indexOf(product) + 1).toString().padLeft(3, '0')}';
          return _ProductCard(
            product: product,
            code: code,
            compact: compact,
            selectMode: _selectMode,
            selected: _selected.contains(product.id),
            threshold: product.lowStockThreshold ?? prefs.lowStockThreshold,
            onToggle: () {
              setState(() {
                if (!_selected.add(product.id)) _selected.remove(product.id);
              });
            },
          );
        },
      ),
    );
  }

  int _columnCount() {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 1100) return 5;
    if (width >= 900) return 4;
    if (width >= 700) return 3;
    return 2;
  }
}

// ---------------------------------------------------------------- widgets

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.code,
    required this.compact,
    required this.selectMode,
    required this.selected,
    required this.threshold,
    required this.onToggle,
  });

  final Product product;
  final String code;
  final bool compact;
  final bool selectMode;
  final bool selected;
  final int threshold;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final low = product.quantity <= threshold;
    return Container(
      padding: EdgeInsets.all(compact ? 7 : 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: selected ? const Color(0xFFdf3f34) : const Color(0xFFe2dfd8),
          width: selected ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: selected ? const Color(0x33f9dfdc) : const Color(0x0b442715),
            blurRadius: selected ? 8 : 10,
            spreadRadius: selected ? 2 : 0,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 23,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9,
                      color: Color(0xFF79736e),
                    ),
                  ),
                ),
                if (selectMode)
                  InkWell(
                    onTap: onToggle,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: Checkbox(
                              value: selected,
                              onChanged: (_) => onToggle(),
                              activeColor: const Color(0xFFd96c20),
                              side: const BorderSide(color: Color(0xFF9a9a97)),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            'Select',
                            style: TextStyle(
                              fontSize: 9,
                              color: Color(0xFF74675b),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: compact ? 72 : 110,
            width: double.infinity,
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 5),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFFf7f3ed),
                borderRadius: BorderRadius.circular(8),
              ),
              child: _photo(),
            ),
          ),
          Text(
            product.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${product.category} · ${product.store}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9, color: Color(0xFF93877b)),
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: low
                      ? const Color(0xFFfff0dc)
                      : const Color(0xFFe7f1e4),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${product.quantity} in stock',
                  style: TextStyle(
                    fontSize: 9,
                    color: low
                        ? const Color(0xFFb96827)
                        : const Color(0xFF5c874f),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            moneyCents(product.priceCents),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF63452f),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            nextExpiryLabel(product),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Color(0xFF87501e),
            ),
          ),
          Text(
            'Stock updated ${stockAgeDays(product)?.toString() ?? '—'}d ago · ${product.activeBatches.length} batch(es)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9, color: Color(0xFF83766a)),
          ),
        ],
      ),
    );
  }

  Widget _photo() {
    final provider = photoProvider(product.photo);
    if (provider != null) {
      return Image(
        image: provider,
        fit: BoxFit.contain,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    }
    if (product.emoji != null && product.emoji!.isNotEmpty) {
      return Center(
        child: Text(
          product.emoji!,
          style: const TextStyle(fontSize: 34, color: Color(0xFFcf8a4b)),
        ),
      );
    }
    return _placeholder();
  }

  Widget _placeholder() {
    return const Center(
      child: Text(
        '▱',
        style: TextStyle(fontSize: 40, color: Color(0xFFcf8a4b)),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 13),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFb8b8b6))),
      ),
      child: const Text(
        'Town Mart  •  QR Checkout Option',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 10, color: Color(0xFF777777)),
      ),
    );
  }
}
