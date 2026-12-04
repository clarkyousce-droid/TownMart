import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';
import '../shell/staff_shell.dart';

class StaffRequestScreen extends StatefulWidget {
  const StaffRequestScreen({super.key, required this.onNavigate});
  final void Function(StaffPage) onNavigate;
  @override
  State<StaffRequestScreen> createState() => _StaffRequestScreenState();
}

class _StaffRequestScreenState extends State<StaffRequestScreen> {
  final _details = TextEditingController();
  String _type = 'Stock';
  bool _saving = false;
  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Staff request',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w600),
            ),
            const Text(
              'Send a request to your administrator.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 18),
            DropdownButtonFormField<String>(
              value: _type,
              decoration: const InputDecoration(labelText: 'Request type'),
              items: const [
                DropdownMenuItem(value: 'Stock', child: Text('Stock')),
                DropdownMenuItem(value: 'Product', child: Text('Product')),
                DropdownMenuItem(value: 'Other', child: Text('Other')),
              ],
              onChanged: (v) => setState(() => _type = v ?? 'Stock'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _details,
              minLines: 4,
              maxLines: 7,
              decoration: const InputDecoration(
                labelText: 'Request details',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            AppButton(
              label: _saving ? 'Sending…' : 'Submit request',
              variant: AppButtonVariant.primary,
              onPressed: _saving ? null : _submit,
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _submit() async {
    final text = _details.text.trim();
    if (text.isEmpty) {
      showAppToast(context, 'Enter request details.');
      return;
    }
    setState(() => _saving = true);
    final c = AppScope.of(context);
    final error = await c.run(
      () => c.repo.submitRequest(StockRequestInput(type: _type, details: text)),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    showAppToast(context, error ?? 'Request received.');
    if (error == null) _details.clear();
  }
}
