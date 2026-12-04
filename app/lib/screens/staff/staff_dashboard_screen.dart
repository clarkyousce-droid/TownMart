import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';
import '../shell/staff_shell.dart';
import '../products_screen.dart';

/// Staff inventory with searchable stock and recorded stock in/out actions.
class StaffDashboardScreen extends StatefulWidget {
  const StaffDashboardScreen({super.key, required this.onNavigate});
  final void Function(StaffPage) onNavigate;
  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final products = c.repo
        .products(c.activeBusinessId)
        .where(
          (p) => '${p.name} ${p.category}'.toLowerCase().contains(
            _query.toLowerCase(),
          ),
        )
        .toList();
    final total = products.fold<int>(0, (sum, p) => sum + p.quantity);
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'STAFF STOCK VIEW',
            style: TextStyle(
              fontSize: 10,
              color: AppColors.muted,
              letterSpacing: 1,
            ),
          ),
          const Text(
            'Inventory',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
          ),
          Text(
            '$total units in stock',
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search products',
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              AppButton(
                label: 'Add product',
                variant: AppButtonVariant.primary,
                onPressed: _addProduct,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (products.isEmpty)
            const EmptyState(
              title: 'No products available',
              message: 'Products in this business will appear here.',
              icon: Icons.inventory_2_outlined,
            )
          else
            for (final product in products) _productCard(product),
          const SizedBox(height: 12),
          AppButton(
            label: 'Create stock request',
            onPressed: () => widget.onNavigate(StaffPage.request),
          ),
        ],
      ),
    );
  }

  Future<void> _addProduct() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => const ProductDialog(),
    );
    if (saved == true && mounted)
      showAppToast(context, 'Product added to inventory.');
  }

  Widget _productCard(Product product) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          SizedBox(
            width: 220,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${product.category} · ${product.quantity} in stock',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          AppButton(
            label: 'Deduct',
            variant: AppButtonVariant.remove,
            onPressed: product.quantity > 0
                ? () => _adjust(product, 'OUT')
                : null,
          ),
          AppButton(
            label: 'Return stock',
            onPressed: () => _adjust(product, 'IN'),
          ),
        ],
      ),
    ),
  );

  Future<void> _adjust(Product product, String direction) async {
    final quantity = await showDialog<int>(
      context: context,
      builder: (context) {
        final field = TextEditingController(text: '1');
        return AlertDialog(
          title: Text(
            direction == 'OUT'
                ? 'Deduct ${product.name}'
                : 'Return ${product.name}',
          ),
          content: TextField(
            controller: field,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Quantity'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, int.tryParse(field.text)),
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );
    if (quantity == null || !mounted) return;
    final c = AppScope.of(context);
    String? error;
    if (direction == 'IN') {
      final today = DateTime.now();
      final expiry = await showDatePicker(
        context: context,
        initialDate: today,
        firstDate: DateTime(today.year, today.month, today.day),
        lastDate: DateTime(today.year + 20),
        helpText: 'Choose the expiry date for returned stock',
      );
      if (expiry == null || !mounted) return;
      final date =
          '${expiry.year.toString().padLeft(4, '0')}-${expiry.month.toString().padLeft(2, '0')}-${expiry.day.toString().padLeft(2, '0')}';
      error = await c.run(() => c.repo.addStock(product.id, quantity, date));
    } else {
      error = await c.run(
        () => c.repo.adjustStock(product.id, quantity, direction),
      );
    }
    if (mounted)
      showAppToast(
        context,
        error ?? (direction == 'OUT' ? 'Stock deducted.' : 'Stock returned.'),
      );
  }
}
