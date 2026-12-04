import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../models/models.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';

class StaffSettingsScreen extends StatefulWidget {
  const StaffSettingsScreen({super.key});
  @override
  State<StaffSettingsScreen> createState() => _StaffSettingsScreenState();
}

class _StaffSettingsScreenState extends State<StaffSettingsScreen> {
  bool _seeded = false;
  late bool _reminders;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final prefs = c.repo.preferences(c.activeBusinessId);
    if (!_seeded) {
      _reminders = prefs.lowStockThreshold > 0;
      _seeded = true;
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Settings',
                style: TextStyle(fontSize: 25, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Low stock reminders'),
                subtitle: const Text('Show low stock indicators in inventory.'),
                value: _reminders,
                onChanged: (value) => setState(() => _reminders = value),
              ),
              const SizedBox(height: 12),
              AppButton(
                label: 'Save preferences',
                variant: AppButtonVariant.primary,
                onPressed: () async {
                  final next = prefs.copyWith(
                    lowStockThreshold: _reminders
                        ? (prefs.lowStockThreshold > 0
                              ? prefs.lowStockThreshold
                              : 5)
                        : 0,
                  );
                  final error = await c.run(
                    () => c.repo.savePreferences(c.activeBusinessId, next),
                  );
                  if (context.mounted)
                    showAppToast(context, error ?? 'Preferences saved.');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
