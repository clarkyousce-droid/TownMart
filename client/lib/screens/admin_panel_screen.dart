import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/brand.dart';

/// Admin control panel with four views: Accounts, Requests, Settings, Reports.
class AdminPanelScreen extends StatefulWidget {
  static String? initialView;

  /// Public ids of the four navigation buttons (the `_view` values they
  /// select).
  static const String panelAccountsNavButton = 'accountsView';
  static const String panelRequestsNavButton = 'requestsView';
  static const String panelSettingsNavButton = 'settingsView';
  static const String panelReportsNavButton = 'reportsView';

  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  String _view = AdminPanelScreen.initialView ?? 'accountsView';
  final _searchAccounts = TextEditingController();
  final _searchRequests = TextEditingController();
  var _reportOffset = 0;
  var _reportPeriod = 'week';
  var _bestDayRange = '30';
  Timer? _requestsPoll;
  var _requestPollInFlight = false;
  var _hasInitialRequestSnapshot = false;
  Set<String> _pendingRequestIds = <String>{};

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    app.loadAccounts();
    _requestPollInFlight = true;
    app.loadRequests().then((_) {
      if (!mounted) return;
      _pendingRequestIds = app.requests
          .where((request) => request.status == 'pending')
          .map((request) => request.id)
          .toSet();
      _hasInitialRequestSnapshot = true;
      _requestPollInFlight = false;
    });
    _requestsPoll = Timer.periodic(const Duration(seconds: 6), (_) async {
      if (!mounted || _requestPollInFlight) return;
      _requestPollInFlight = true;
      try {
        final state = context.read<AppState>();
        await state.loadRequests();
        final pending = state.requests
            .where((request) => request.status == 'pending')
            .toList();
        final pendingIds = pending.map((request) => request.id).toSet();
        if (_hasInitialRequestSnapshot) {
          final arrived = pending.where(
            (request) => !_pendingRequestIds.contains(request.id),
          );
          if (arrived.isNotEmpty)
            state.notify('New staff request from ${arrived.first.name}.');
        }
        _pendingRequestIds = pendingIds;
        _hasInitialRequestSnapshot = true;
      } finally {
        _requestPollInFlight = false;
      }
    });
    app.loadHistory();
    _reloadReport();
    (app.loadBestDay(range: _bestDayRange));
  }

  @override
  void dispose() {
    _requestsPoll?.cancel();
    _searchAccounts.dispose();
    _searchRequests.dispose();
    super.dispose();
  }

  void _select(String view) => setState(() => _view = view);

  void _reloadReport() {
    context.read<AppState>().loadReports(
      period: _reportPeriod,
      offset: _reportOffset,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final wide = MediaQuery.sizeOf(context).width >= 1024;
    return Scaffold(
      backgroundColor: AppColors.loginBackdrop,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (wide)
            _PanelSidebar(user: app, currentView: _view, onSelect: _select),
          Expanded(
            child: switch (_view) {
              'accountsView' => _AccountsView(search: _searchAccounts),
              'requestsView' => _RequestsView(search: _searchRequests),
              'settingsView' => const _SettingsView(),
              _ => _ReportsView(
                period: _reportPeriod,
                onPeriod: (v) => setState(() {
                  _reportPeriod = v;
                  _reloadReport();
                }),
                onPrev: () => setState(() {
                  _reportOffset -= 1;
                  _reloadReport();
                }),
                onNext: () => setState(() {
                  if (_reportOffset < 0) _reportOffset += 1;
                  _reloadReport();
                }),
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _PanelSidebar extends StatelessWidget {
  const _PanelSidebar({
    required this.user,
    required this.currentView,
    required this.onSelect,
  });
  final AppState user;
  final String currentView;
  final void Function(String) onSelect;

  static const _navs = [
    (key: AdminPanelScreen.panelAccountsNavButton, label: 'Accounts'),
    (key: AdminPanelScreen.panelRequestsNavButton, label: 'Requests'),
    (key: AdminPanelScreen.panelSettingsNavButton, label: 'Settings'),
    (key: AdminPanelScreen.panelReportsNavButton, label: 'Reports'),
  ];

  @override
  Widget build(BuildContext context) {
    final pendingCount = user.requests
        .where((request) => request.status == 'pending')
        .length;
    return SizedBox(
      width: 190,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            child: Row(
              children: [
                BrandSeal(
                  name: user.activeBusiness?.name ?? 'Inventory',
                  accent: user.activeBusiness?.accent ?? '',
                ),
                const SizedBox(width: 8),
                Text(
                  'Team Access',
                  style: TextStyle(fontSize: 14, color: AppColors.ink),
                ),
              ],
            ),
          ),
          for (final nav in _navs)
            InkWell(
              key: Key(nav.key),
              onTap: () => onSelect(nav.key),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 13,
                  horizontal: 24,
                ),
                decoration: BoxDecoration(
                  color: nav.key == currentView
                      ? AppColors.orange
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        nav.label,
                        style: TextStyle(
                          color: nav.key == currentView
                              ? Colors.white
                              : AppColors.ink,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (nav.key == AdminPanelScreen.panelRequestsNavButton &&
                        pendingCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.red,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$pendingCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(
              user.profile.name,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- accounts

class _AccountsView extends StatelessWidget {
  const _AccountsView({required this.search});
  final TextEditingController search;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final query = search.text.trim().toLowerCase();
    final accounts = [
      for (final a in app.accounts)
        if (query.isEmpty ||
            '${a.name} ${a.email} ${a.role}'.toLowerCase().contains(query))
          a,
    ];
    return Scaffold(
      backgroundColor: AppColors.loginBackdrop,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(32, 26, 32, 32),
        children: [
          const Text('Admin Panel', style: AppText.pageTitle),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: AppSearchField(
                  controller: search,
                  hint: 'Search accounts',
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: '＋ Create account',
                onPressed: () => _createAccount(context),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (app.accounts.isEmpty)
            Column(
              children: [
                Text('No staff accounts yet', style: AppText.small),
                Text(
                  'Create an account to add a staff member to the panel.',
                  style: AppText.tiny,
                ),
              ],
            ),
          for (final a in accounts) _accountRow(context, a),
        ],
      ),
    );
  }

  Future<void> _createAccount(BuildContext context) async {
    final name = TextEditingController();
    final username = TextEditingController();
    final email = TextEditingController();
    final password = TextEditingController();
    final confirm = TextEditingController();
    final role = ValueNotifier('Staff');
    final error = ValueNotifier('');
    final selectedBusinesses = <String>{};
    final state = context.read<AppState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Create staff account'),
        content: StatefulBuilder(
          builder: (context, setDlg) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _input(name, 'Full name', 'e.g. Jamie Tang'),
                const SizedBox(height: 6),
                _input(username, 'Username', 'jtang'),
                const SizedBox(height: 6),
                _input(email, 'Email address', 'jamie@example.com'),
                const SizedBox(height: 6),
                const Text('Role', style: AppText.tiny),
                DropdownButtonFormField<String>(
                  value: role.value,
                  items: const [
                    DropdownMenuItem<String>(
                      value: 'Staff',
                      child: Text('Staff'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'Manager',
                      child: Text('Manager'),
                    ),
                  ],
                  onChanged: (v) => setDlg(() => role.value = v ?? 'Staff'),
                ),
                const SizedBox(height: 6),
                _input(password, 'Temporary password', '', obscureText: true),
                const SizedBox(height: 6),
                _input(confirm, 'Confirm password', '', obscureText: true),
                const SizedBox(height: 6),
                const Text(
                  'Assign to businesses',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
                for (final b in state.businesses)
                  CheckboxListTile(
                    value: selectedBusinesses.contains(b.id),
                    onChanged: (v) => setDlg(
                      () => (v ?? false)
                          ? selectedBusinesses.add(b.id)
                          : selectedBusinesses.remove(b.id),
                    ),
                    title: Text(b.name, style: const TextStyle(fontSize: 12)),
                    controlAffinity: ListTileControlAffinity.leading,
                    visualDensity: VisualDensity.compact,
                  ),
                if (error.value.isNotEmpty)
                  Text(
                    error.value,
                    style: const TextStyle(color: AppColors.red, fontSize: 12),
                  ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (name.text.trim().isEmpty) {
                error.value = "Enter the staff member's name.";
                return;
              }
              if (username.text.trim().isEmpty ||
                  password.text.length < 8 ||
                  confirm.text != password.text) {
                error.value = 'Check username and password fields.';
                return;
              }
              if (selectedBusinesses.isEmpty) {
                error.value =
                    'Assign this staff account to at least one business.';
                return;
              }
              Navigator.of(context).pop(true);
            },
            child: const Text('Create account'),
          ),
        ],
      ),
    );
    if (saved == true) {
      state
          .createAccount(
            username: username.text.trim(),
            name: name.text.trim(),
            email: email.text.trim(),
            password: password.text,
            role: role.value,
            businessIds: selectedBusinesses.toList(),
          )
          .then((err) => state.notify(err ?? 'Staff account created.'));
    }
    for (final c in [name, username, email, password, confirm, role, error])
      c.dispose();
  }

  Widget _input(
    TextEditingController c,
    String label,
    String hint, {
    bool obscureText = false,
  }) {
    return TextField(
      controller: c,
      obscureText: obscureText,
      decoration: InputDecoration(
        hintText: hint,
        labelStyle: AppText.tiny,
        hintStyle: AppText.tiny,
      ),
    );
  }

  Widget _accountRow(BuildContext context, AppUser a) {
    final app = context.watch<AppState>();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: AppColors.orange,
                  child: Text(
                    initials(a.name),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(a.email, style: AppText.tiny),
                      Text('@${a.username}', style: AppText.micro),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    a.role,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                AppButton(
                  label: a.active == false ? 'Enable' : 'Disable',
                  variant: AppButtonVariant.soft,
                  dense: true,
                  onPressed: () async {
                    final err = await app.setAccountActive(
                      id: a.id,
                      active: a.active == false,
                    );
                    if (err != null)
                      app.notify(err);
                    else
                      app.notify(
                        'Account ${a.active == false ? 'enabled' : 'disabled'}.',
                      );
                  },
                ),
                const SizedBox(width: 6),
                AppButton(
                  label: 'Reset password',
                  variant: AppButtonVariant.soft,
                  dense: true,
                  onPressed: () async {
                    final password = await showDialog<String?>(
                      context: context,
                      builder: (_) => AlertDialog(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        title: Text('New password for ${a.name}'),
                        content: TextField(
                          autofocus: true,
                          obscureText: true,
                          decoration: const InputDecoration(
                            hintText: 'At least 8 characters',
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop('ok'),
                            child: const Text('Set password'),
                          ),
                        ],
                      ),
                    );
                    if (password != null && password.isNotEmpty) {
                      final err = await app.resetAccountPassword(
                        id: a.id,
                        password: password,
                      );
                      if (err != null)
                        app.notify(err);
                      else
                        app.notify('Password reset.');
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- requests

class _RequestsView extends StatelessWidget {
  const _RequestsView({required this.search});
  final TextEditingController search;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final query = search.text.trim().toLowerCase();
    final requests = [
      for (final r in app.requests)
        if (query.isEmpty ||
            '${r.name} ${r.product} ${r.status}'.toLowerCase().contains(query))
          r,
    ];

    return Scaffold(
      backgroundColor: AppColors.loginBackdrop,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(32, 26, 32, 32),
        children: [
          const Text('Admin Panel', style: AppText.pageTitle),
          const SizedBox(height: 18),
          AppSearchField(
            controller: search,
            hint: 'Search requests',
            onChanged: (_) => _loadRequests(context),
          ),
          const SizedBox(height: 12),
          for (final r in requests) _requestRow(context, r),
        ],
      ),
    );
  }

  void _loadRequests(BuildContext context) {
    context.read<AppState>().loadRequests();
  }

  Widget _requestRow(BuildContext context, StaffRequest r) {
    final app = context.watch<AppState>();
    final isPending = r.status != 'approved' && r.status != 'denied';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                Text(formatDate(r.date), style: AppText.micro),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Request: ${r.quantity} more ${r.product}',
              style: AppText.tiny,
            ),
            const SizedBox(height: 8),
            if (isPending)
              Row(
                children: [
                  AppButton(
                    label: 'Approve',
                    variant: AppButtonVariant.soft,
                    dense: true,
                    onPressed: () async {
                      final err = await app.resolveRequest(
                        id: r.id,
                        status: 'approved',
                      );
                      if (err != null)
                        app.notify(err);
                      else
                        app.notify('Request approved.');
                      _loadRequests(context);
                    },
                  ),
                  const SizedBox(width: 6),
                  AppButton(
                    label: 'Deny',
                    variant: AppButtonVariant.cancel,
                    dense: true,
                    onPressed: () async {
                      final err = await app.resolveRequest(
                        id: r.id,
                        status: 'denied',
                      );
                      if (err != null)
                        app.notify(err);
                      else
                        app.notify('Request denied.');
                      _loadRequests(context);
                    },
                  ),
                ],
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  r.status,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- settings

class _SettingsView extends StatelessWidget {
  const _SettingsView();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: AppColors.loginBackdrop,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(32, 26, 32, 32),
        children: [
          const Text('Admin Panel', style: AppText.pageTitle),
          const SizedBox(height: 18),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Profile settings',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    'Update the name and picture shown in the admin panel.',
                    style: AppText.tiny,
                  ),
                  const SizedBox(height: 14),
                  _ProfileCard(app: app),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Preferences',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _PrefsCard(app: app),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Businesses',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      AppButton(
                        label: 'Add business',
                        onPressed: () => _addBusiness(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final b in app.businesses) _BusinessRow(business: b),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Future<void> _addBusiness(BuildContext context) async {
    final name = TextEditingController();
    final accent = TextEditingController(text: '#e77c1f');
    final error = ValueNotifier('');
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Add business'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Business name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: accent,
              decoration: const InputDecoration(labelText: 'Brand accent'),
            ),
            if (error.value.isNotEmpty)
              Text(
                error.value,
                style: const TextStyle(color: AppColors.red, fontSize: 12),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final n = name.text.trim();
              if (n.length < 2 || n.length > 40) {
                error.value = 'Business names must be 2 to 40 characters.';
                return;
              }
              Navigator.of(context).pop(true);
            },
            child: const Text('Add business'),
          ),
        ],
      ),
    );
    if (saved == true) {
      final err = await context.read<AppState>().createBusiness(
        name: name.text.trim(),
        accent: accent.text,
      );
      if (err != null)
        context.read<AppState>().notify(err);
      else
        context.read<AppState>().notify('Business added.');
    }
    name.dispose();
    accent.dispose();
    error.dispose();
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final name = TextEditingController(text: app.profile.name);
    final email = TextEditingController(text: app.profile.email);
    return Column(
      children: [
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Display name'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: email,
          decoration: const InputDecoration(labelText: 'Email address'),
        ),
        const SizedBox(height: 8),
        AppButton(
          label: 'Save changes',
          variant: AppButtonVariant.primary,
          onPressed: () {
            app
                .saveProfile(
                  Profile(
                    name: name.text.trim(),
                    email: email.text.trim(),
                    photo: app.profile.photo,
                  ),
                )
                .then((err) {
                  if (err != null)
                    app.notify(err);
                  else
                    app.notify('Profile saved.');
                });
          },
        ),
      ],
    );
  }
}

class _PrefsCard extends StatelessWidget {
  const _PrefsCard({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Compact inventory cards',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
        Switch(
          value: app.preferences.compactCards,
          onChanged: (v) => app.savePreferences(
            Preferences(
              compactCards: v,
              lowStockThreshold: app.preferences.lowStockThreshold,
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 70,
          child: TextField(
            controller: TextEditingController(
              text: '${app.preferences.lowStockThreshold}',
            ),
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Low stock reminder level',
            ),
          ),
        ),
      ],
    );
  }
}

class _BusinessRow extends StatelessWidget {
  const _BusinessRow({required this.business});
  final BusinessRef business;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                business.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            AppButton(
              label: 'Rename',
              variant: AppButtonVariant.soft,
              dense: true,
              onPressed: () async {
                final field = TextEditingController(text: business.name);
                final newName = await showDialog<String?>(
                  context: context,
                  builder: (_) => AlertDialog(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    title: Text('Rename ${business.name}'),
                    content: TextField(
                      controller: field,
                      decoration: const InputDecoration(),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () =>
                            Navigator.of(context).pop(field.text.trim()),
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                );
                field.dispose();
                if (newName != null && newName.trim().isNotEmpty) {
                  final err = await app.renameBusiness(
                    business.id,
                    name: newName.trim(),
                  );
                  if (err != null)
                    app.notify(err);
                  else
                    app.notify('Business renamed.');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- reports

class _ReportsView extends StatelessWidget {
  const _ReportsView({
    required this.period,
    required this.onPeriod,
    required this.onPrev,
    required this.onNext,
  });

  final String period;
  final void Function(String period) onPeriod;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final report = app.report;
    return Scaffold(
      backgroundColor: AppColors.loginBackdrop,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(32, 26, 32, 32),
        children: [
          const Text(
            'REPORT',
            style: TextStyle(
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
              fontSize: 11,
              color: AppColors.orangeDark,
            ),
          ),
          const SizedBox(height: 4),
          const Text('Sales performance', style: AppText.pageTitle),
          const SizedBox(height: 14),
          Row(
            children: [
              InkWell(
                onTap: onPrev,
                child: Icon(
                  Icons.arrow_back,
                  size: 22,
                  color: AppColors.softButtonInk,
                ),
              ),
              const SizedBox(width: 6),
              for (final p in ['day', 'week', 'month', 'year'])
                Expanded(
                  child: InkWell(
                    onTap: () => onPeriod(p),
                    child: Container(
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: period == p ? AppColors.orange : AppColors.gold,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        p == 'week'
                            ? 'Week'
                            : p.length == 3
                            ? p[0].toUpperCase() + p.substring(1)
                            : p.toUpperCase(),
                        style: TextStyle(
                          color: period == p ? Colors.white : AppColors.ink,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 6),
              InkWell(
                onTap: onNext,
                child: Icon(
                  Icons.arrow_forward,
                  size: 22,
                  color: AppColors.softButtonInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(report?.periodLabel ?? 'This week', style: AppText.tiny),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  'Total Sales',
                  money(report?.totalSalesCents ?? 0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  'Total Orders',
                  report?.orderCount != null ? '${report?.orderCount}' : '0',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            report?.summaryText ??
                'Sales totals for the selected period will appear here.',
            style: AppText.tiny,
          ),
          const SizedBox(height: 10),
          Text(
            'Top Selling Products',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          ...report?.topSelling.isNotEmpty == true
              ? report!.topSelling
                    .take(8)
                    .map(
                      (p) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Text(
                              '${p.rank}',
                              style: const TextStyle(
                                color: AppColors.detailInk,
                              ),
                            ),
                            Expanded(child: Text(p.name, style: AppText.tiny)),
                            Text(
                              '${p.quantity}',
                              style: const TextStyle(
                                color: AppColors.detailInk,
                              ),
                            ),
                            Text(
                              money(p.amountCents),
                              style: const TextStyle(color: AppColors.priceInk),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList()
              : [
                  Text(
                    'No checkout sales have been recorded yet.',
                    style: AppText.tiny,
                  ),
                ],
          const SizedBox(height: 10),
          Text(
            'Sales Graph',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          if (report?.hasSales == true)
            Row(
              children: [
                for (final b in report!.buckets)
                  _SalesBar(b.label, b.totalCents),
              ],
            )
          else if (report?.hasSales == false)
            Text(
              'No checkout sales have been recorded for this period.',
              style: AppText.tiny,
            ),
        ],
      ),
    );
  }

  Widget _StatCard(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        Text(label, style: AppText.tiny),
      ],
    );
  }

  Widget _SalesBar(String label, int cents) {
    return Column(
      children: [
        Container(
          width: 40,
          height: 110,
          decoration: BoxDecoration(
            color: AppColors.statBar,
            borderRadius: BorderRadius.circular(3),
          ),
          child: SizedBox(),
        ),
        Text(label, style: AppText.micro),
      ],
    );
  }
}
