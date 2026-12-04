import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/expiry.dart';
import '../models/models.dart';
import '../state/app_state.dart';

/// Inventory grid + overview stats + low-stock notice + "Select items" mode.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final TextEditingController _search = TextEditingController();
  String _category = '';
  bool _selectMode = false;
  final Set<String> _selected = <String>{};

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

  List<Product> _filtered(List<Product> products) {
    final query = _search.text.trim().toLowerCase();
    final category = _category;
    return [
      for (final product in products)
        if ((query.isEmpty ||
                (product.name + ' ' + product.category + ' ' + product.store)
                    .toLowerCase()
                    .contains(query)) &&
            (category.isEmpty || product.category == category))
          product,
    ];
  }

  bool _isLow(Product p) => p.quantity <= p.lowStockThreshold;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final products = app.products;
    final totalUnits = products.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );
    final visible = _filtered(products);
    final plotted = products.take(4).toList();
    final maxStock = plotted.fold<int>(
      0,
      (max, p) => math.max(max, p.quantity),
    );

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Overview(
              totalUnits: totalUnits,
              plotted: plotted,
              maxStock: maxStock,
            ),
            const SizedBox(height: 12),
            _ExpiryWatch(products: products),
            const SizedBox(height: 20),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('INVENTORY OVERVIEW', style: AppText.eyebrow),
                        const SizedBox(height: 2),
                        Text('Inventory', style: AppText.pageTitle),
                        const SizedBox(height: 6),
                        Chip(
                          label: Text(
                            '${products.length}',
                            style: AppText.small,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppButton(
                          label: _selectMode
                              ? 'Done selecting'
                              : 'Select items',
                          active: _selectMode,
                          onPressed: () => setState(() {
                            _selectMode = !_selectMode;
                            if (!_selectMode) _selected.clear();
                          }),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _Tools(
                  search: _search,
                  category: _category,
                  categories: app.categories,
                  onChanged: () => setState(() {}),
                ),
                const SizedBox(height: 14),
                if (_selectMode)
                  AppButton(
                    label: 'Remove ${_selected.length}',
                    variant: AppButtonVariant.remove,
                    disabled: _selected.isEmpty,
                    onPressed: () => _showRemoveDialog(_selected.toList()),
                  ),
                const SizedBox(height: 14),
                if (products.isEmpty)
                  _Empty(
                    heading: 'No products yet',
                    text: 'Products will appear here after you add them to your inventory.',
                  )
                else if (visible.isEmpty)
                  const _Empty(
                    heading: 'No matching products',
                    text: 'Try another search or category.',
                  )
                else
                  Column(
                    children: [
                      for (final product in visible)
                        _Card(
                          product: product,
                          code:
                              'TM-${(products.indexOf(product) + 1).toString().padLeft(3, '0')}',
                          selectMode: _selectMode,
                          selected: _selected.contains(product.id),
                          onToggle: () => setState(() {
                            if (_selected.contains(product.id)) {
                              _selected.remove(product.id);
                            } else {
                              _selected.add(product.id);
                            }
                          }),
                        ),
                    ],
                  ),
              ],
            ),
            const Spacer(),
            Text('Town Mart • Inventory', style: AppText.tiny),
          ],
        ),
      ),
    );
  }

  void _showRemoveDialog(List<String> ids) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove selected products?'),
        content: const Text(
          "This action removes the selected products from your browser's "
          "demo inventory.",
        ),
        actions: [
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.cancel,
            onPressed: () => Navigator.pop(context),
          ),
          AppButton(
            label: 'Remove',
            variant: AppButtonVariant.solidRemove,
            onPressed: () {
              Navigator.pop(context);
              final app = context.read<AppState>();
              unawaited(
                app.removeProducts(ids).then((error) {
                  if (error != null) {
                    app.notify(error);
                    return;
                  }
                  app.notify(
                    '${ids.length} product${ids.length == 1 ? '' : 's'} removed.',
                  );
                }),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.totalUnits,
    required this.plotted,
    required this.maxStock,
  });

  final int totalUnits;
  final List<Product> plotted;
  final int maxStock;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Units in stock', style: AppText.tiny),
              const SizedBox(height: 2),
              Text('$totalUnits', style: AppText.pageTitle),
            ],
          ),
        ),
        const Spacer(),
        Row(
          children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: Semantics(
                  label:
                      '${i < plotted.length ? plotted[i].quantity : 0} units in stock',
                  child: Container(
                    width: 4,
                    height: math
                        .max(
                          0,
                          (i < plotted.length ? plotted[i].quantity : 0) /
                              (maxStock == 0 ? 1 : maxStock) *
                              57,
                        )
                        .toDouble(),
                    margin: const EdgeInsets.only(left: 4),
                    decoration: BoxDecoration(
                      color: AppColors.statBar,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ExpiryWatch extends StatelessWidget {
  const _ExpiryWatch({required this.products});

  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    final expiring = expiringBatches(products);
    final needsCheck = productsNeedingExpiryCheck(products);
    final isWarn = expiring.isNotEmpty || needsCheck.isNotEmpty;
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
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isWarn ? AppColors.stockLowBg : AppColors.paper,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isWarn ? AppColors.stockLowInk : AppColors.line,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isWarn ? AppColors.stockLowInk : AppColors.brandSeal,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              isWarn ? '!' : '✓',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 10),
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
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  lines.isEmpty
                      ? 'No active stock is nearing expiry or missing an expiry date.'
                      : lines.join('\n'),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.tiny,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tools extends StatelessWidget {
  const _Tools({
    required this.search,
    required this.category,
    required this.categories,
    required this.onChanged,
  });

  final TextEditingController search;
  final String category;
  final List<String> categories;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: AppSearchField(
            controller: search,
            hint: 'Search inventory',
            onChanged: (_) => onChanged(),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 120,
          child: DropdownButtonFormField<String>(
            value: category,
            items: [
              const DropdownMenuItem<String>(
                value: '',
                child: Text('Category', style: AppText.tiny),
              ),
              for (final c in categories)
                DropdownMenuItem<String>(
                  value: c,
                  child: Text(c, style: AppText.tiny),
                ),
            ],
            onChanged: (_) => onChanged(),
            isExpanded: true,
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
                borderSide: const BorderSide(color: AppColors.fieldBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: const BorderSide(color: AppColors.orange),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({this.heading = '', this.text = ''});

  final String heading;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(heading, style: AppText.pageTitle),
        const SizedBox(height: 6),
        Text(text, style: AppText.base),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.product,
    required this.code,
    required this.selectMode,
    required this.selected,
    required this.onToggle,
  });

  final Product product;
  final String code;
  final bool selectMode;
  final bool selected;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final product = this.product;
    final low = product.quantity <= product.lowStockThreshold;
    final photo = product.photo.isNotEmpty
        ? Image.memory(
            base64Decode(product.photo.split(',').last),
            width: 84,
            height: 66,
            fit: BoxFit.cover,
          )
        : Container(
            width: 84,
            height: 66,
            alignment: Alignment.center,
            child: const Text(
              '▱',
              style: TextStyle(color: AppColors.codeInk, fontSize: 30),
            ),
          );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: 84, child: photo),
            const SizedBox(width: 10),
            Text(
              code,
              style: const TextStyle(fontSize: 12, color: AppColors.detailInk),
            ),
            const SizedBox(width: 6),
            if (selectMode)
              Checkbox(value: selected, onChanged: (_) => onToggle())
            else
              const SizedBox(width: 18),
            const SizedBox(width: 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${product.category} · ${product.store}',
                    style: AppText.tiny,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${product.quantity} in stock',
                    style: TextStyle(
                      fontSize: 14,
                      color: low ? AppColors.stockLowInk : AppColors.ink,
                      fontWeight: low ? FontWeight.w600 : null,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    nextExpiryLabel(product),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF87501e),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Stock updated ${stockAgeDays(product)?.toString() ?? '—'}d ago · ${product.activeBatches.length} batch(es)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.detailInk,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              moneyOf(product.priceCents),
              style: const TextStyle(fontSize: 16, color: AppColors.priceInk),
            ),
          ],
        ),
      ),
    );
  }
}
