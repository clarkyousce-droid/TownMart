import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';
import '../../widgets/photo_field.dart';

/// Settings section of the control panel — `settingsView` in
/// `admin-panel.html` + the profile / preferences / business handlers.
class SettingsPanel extends StatefulWidget {
  const SettingsPanel({super.key});

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  String _photo = '';
  bool _seeded = false;
  String? _profileMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------- profile

  Future<void> _changePhoto() async {
    final picked = await choosePhoto(context);
    if (picked == null || !mounted) return;
    setState(() => _photo = picked);
  }

  Future<void> _saveProfile() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final controller = AppScope.of(context);
    final error = await controller.run(
      () => controller.repo.saveProfile(
        Profile(name: name, email: _emailController.text.trim(), photo: _photo),
      ),
    );
    if (!mounted) return;
    if (error != null) {
      showAppToast(context, error);
      return;
    }
    setState(() => _profileMessage = 'Saved on this browser.');
    showAppToast(context, 'Profile settings saved.');
  }

  // ---------------------------------------------------------- preferences

  Future<void> _savePreferences(BusinessPreferences next) async {
    final controller = AppScope.of(context);
    final error = await controller.run(
      () => controller.repo.savePreferences(controller.activeBusinessId, next),
    );
    if (!mounted || error != null) showAppToast(context, error ?? '');
  }

  // ------------------------------------------------------------ businesses

  Future<void> _addBusiness() async {
    final added = await showDialog<bool>(
      context: context,
      builder: (context) => const BusinessDialog(),
    );
    if (added != true || !mounted) return;
    showAppToast(context, 'Business added.');
  }

  Future<void> _renameBusiness(Business business) async {
    final next = await showDialog<String>(
      context: context,
      builder: (context) => RenameBusinessDialog(business: business),
    );
    if (next == null || !mounted) return;
    final controller = AppScope.of(context);
    final error = await controller.run(
      () => controller.repo.renameBusiness(business.id, next),
    );
    if (!mounted) return;
    showAppToast(context, error ?? 'Business renamed.');
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final business = controller.activeBusiness;
    final prefs = controller.repo.preferences(business.id);

    if (!_seeded) {
      _seeded = true;
      final profile = controller.profile;
      _nameController.text = profile.name == 'Admin Name'
          ? (controller.currentUser?.name ?? profile.name)
          : profile.name;
      _emailController.text = controller.currentUser?.email ?? profile.email;
      _photo = profile.photo;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(),
        const SizedBox(height: 16),
        _profileCard(controller),
        const SizedBox(height: 16),
        _preferencesCard(prefs),
        const SizedBox(height: 16),
        _businessesCard(controller),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _heading() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        Text(
          'Admin Panel',
          style: TextStyle(
            fontSize: 29,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.6,
            color: Color(0xFF625e5a),
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Settings',
          style: TextStyle(fontSize: 13, color: Color(0xFF746c65)),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- cards

  Widget _card(Widget child) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFf5f5f3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFd0ceca)),
      ),
      child: child,
    );
  }

  Widget _cardHeading(String title, String subtitle, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 17),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.45,
                    color: Color(0xFF827b74),
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing],
        ],
      ),
    );
  }

  // --------------------------------------------------------------- profile

  Widget _profileCard(AppControllerRef controller) {
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeading(
            'Profile settings',
            'Update the name and picture shown in the admin panel.',
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final fields = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel('Display name'),
                  TextField(
                    controller: _nameController,
                    maxLength: 60,
                    decoration: const InputDecoration(counterText: ''),
                  ),
                  const SizedBox(height: 13),
                  _fieldLabel('Email address'),
                  TextField(
                    controller: _emailController,
                    maxLength: 120,
                    readOnly: true,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      counterText: '',
                      helperText: 'Account email is managed by sign-in.',
                    ),
                  ),
                ],
              );
              final picture = _profilePicture();
              if (constraints.maxWidth < 520) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [picture, const SizedBox(height: 20), fields],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  picture,
                  const SizedBox(width: 24),
                  Expanded(child: fields),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.only(top: 13),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFFe7e1d9))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _profileMessage ?? '',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64834d),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                AppButton(
                  label: 'Save changes',
                  variant: AppButtonVariant.primary,
                  height: 36,
                  fontSize: 11,
                  onPressed: _saveProfile,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _profilePicture() {
    final provider = photoProvider(_photo);
    return SizedBox(
      width: 120,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            alignment: Alignment.center,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFFe7ddd1),
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [
                BoxShadow(color: Color(0xFFddd3c7), spreadRadius: 1),
              ],
            ),
            child: provider != null
                ? Image(image: provider, fit: BoxFit.cover)
                : Text(
                    initials(_nameController.text),
                    style: const TextStyle(
                      fontSize: 20,
                      color: Color(0xFF96512d),
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: 'Change photo',
            height: 32,
            fontSize: 10,
            onPressed: _changePhoto,
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------- preferences

  Widget _preferencesCard(BusinessPreferences prefs) {
    final controller = AppScope.of(context);
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeading(
            'Preferences',
            'Customize your workspace.',
          ),
          _preferenceRow(
            title: 'Compact inventory cards',
            caption: 'Use a tighter product grid on the inventory page.',
            control: SizedBox(
              width: 17,
              height: 17,
              child: Checkbox(
                value: prefs.compactCards,
                activeColor: const Color(0xFFd87513),
                side: const BorderSide(color: Color(0xFF9a9a97)),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                onChanged: (value) => _savePreferences(
                  prefs.copyWith(compactCards: value ?? false),
                ),
              ),
            ),
          ),
          _preferenceRow(
            title: 'Low stock reminder level',
            caption:
                'Show a reminder when product quantity is at or below this '
                'number.',
            control: SizedBox(
              width: 76,
              height: 34,
              child: TextFormField(
                key: ValueKey('threshold-${controller.activeBusinessId}'),
                initialValue: '${prefs.lowStockThreshold}',
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                ),
                onFieldSubmitted: (value) => _commitThreshold(value, prefs),
                onChanged: (value) {
                  if (value.isEmpty) return;
                  final parsed = int.tryParse(value.trim());
                  if (parsed == null) return;
                  _commitThreshold(value, prefs);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _commitThreshold(String value, BusinessPreferences prefs) {
    var parsed = int.tryParse(value.trim());
    if (parsed == null) return;
    if (parsed < 0) parsed = 0;
    if (parsed > 999) parsed = 999;
    if (parsed == prefs.lowStockThreshold) return;
    _savePreferences(prefs.copyWith(lowStockThreshold: parsed));
  }

  Widget _preferenceRow({
    required String title,
    required String caption,
    required Widget control,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 55),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFe5dfd7))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  caption,
                  style: const TextStyle(
                    fontSize: 10,
                    height: 1.35,
                    color: Color(0xFF827b74),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          control,
        ],
      ),
    );
  }

  // ------------------------------------------------------------- businesses

  Widget _businessesCard(AppControllerRef controller) {
    final businesses = controller.visibleBusinesses;
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardHeading(
            'Businesses',
            'Manage the stores available in your workspace.',
            trailing: AppButton(
              label: 'Add business',
              variant: AppButtonVariant.primary,
              height: 34,
              fontSize: 10,
              onPressed: _addBusiness,
            ),
          ),
          if (businesses.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'No businesses yet.',
                style: TextStyle(fontSize: 11, color: Color(0xFF827b74)),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < businesses.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _businessRow(businesses[i]),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _businessRow(Business business) {
    final controller = AppScope.of(context);
    final isDefault = business.id == controller.activeBusinessId;
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFfffaf4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  business.name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Created ${formatShortDate(business.createdAt)}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF756d63),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          AppButton(
            label: isDefault ? 'Default store' : 'Set as default',
            height: 34,
            fontSize: 10,
            onPressed: isDefault
                ? null
                : () async {
                    final error = await controller.switchBusiness(business.id);
                    if (mounted) {
                      showAppToast(
                        context,
                        error ?? 'Default store updated.',
                      );
                    }
                  },
          ),
          const SizedBox(width: 6),
          AppButton(
            label: 'Edit',
            height: 34,
            fontSize: 10,
            onPressed: () => _renameBusiness(business),
          ),
        ],
      ),
    );
  }

  Widget _fieldLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: Color(0xFF43382f),
      ),
    ),
  );
}

/// Alias so the private helpers above can name the controller type without
/// importing the state layer into every signature.
typedef AppControllerRef = AppScope;

// ------------------------------------------------------------ add business

class BusinessDialog extends StatefulWidget {
  const BusinessDialog({super.key});

  @override
  State<BusinessDialog> createState() => _BusinessDialogState();
}

class _BusinessDialogState extends State<BusinessDialog> {
  static const _accents = <String>[
    '#e77c1f',
    '#d87513',
    '#71834e',
    '#74984a',
    '#4b87a5',
    '#a35b87',
    '#d6a321',
    '#b5423a',
  ];

  final _nameController = TextEditingController();
  String _accent = '#e77c1f';
  String? _message;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    if (name.length < 2 || name.length > 40) {
      setState(() => _message = 'Business names must be 2 to 40 characters.');
      return;
    }
    setState(() => _saving = true);
    final controller = AppScope.of(context);
    final error = await controller.run(
      () => controller.repo.createBusiness(name, _accent),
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
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: SingleChildScrollView(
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
                          Eyebrow('Business settings'),
                          SizedBox(height: 4),
                          Text(
                            'Add business',
                            style: TextStyle(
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
                const SizedBox(height: 16),
                const Text(
                  'Business name',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF43382f),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _nameController,
                  maxLength: 40,
                  autofocus: true,
                  decoration: const InputDecoration(counterText: ''),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Brand accent',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF43382f),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final accent in _accents)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _accent = accent),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: hexColor(accent),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _accent == accent
                                  ? AppColors.ink
                                  : Colors.white,
                              width: _accent == accent ? 2 : 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (_message != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _message!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFb52d28),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AppButton(
                      label: 'Cancel',
                      height: 38,
                      fontSize: 11,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    AppButton(
                      label: _saving ? 'Saving…' : 'Add business',
                      variant: AppButtonVariant.primary,
                      height: 38,
                      fontSize: 11,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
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
}

class RenameBusinessDialog extends StatefulWidget {
  const RenameBusinessDialog({super.key, required this.business});

  final Business business;

  @override
  State<RenameBusinessDialog> createState() => _RenameBusinessDialogState();
}

class _RenameBusinessDialogState extends State<RenameBusinessDialog> {
  late final TextEditingController _controller;
  String? _message;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.business.name);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final next = _controller.text.trim();
    if (next.length < 2 || next.length > 40) {
      setState(() => _message = 'Business names must be 2 to 40 characters.');
      return;
    }
    setState(() => _saving = true);
    final controller = AppScope.of(context);
    final error = await controller.run(
      () => controller.repo.renameBusiness(widget.business.id, next),
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _message = error;
      });
      return;
    }
    Navigator.of(context).pop(next);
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
              const Text(
                'Rename business',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              const Text(
                'Rename business (2–40 characters):',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                maxLength: 40,
                autofocus: true,
                decoration: const InputDecoration(counterText: ''),
                onSubmitted: (_) => _submit(),
              ),
              if (_message != null) ...[
                const SizedBox(height: 10),
                Text(
                  _message!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFFb52d28),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    label: 'Cancel',
                    height: 38,
                    fontSize: 11,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 12),
                  AppButton(
                    label: _saving ? 'Saving…' : 'Rename',
                    variant: AppButtonVariant.primary,
                    height: 38,
                    fontSize: 11,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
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
