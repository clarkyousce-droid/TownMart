import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/brand.dart';
import 'admin_panel_screen.dart';
import 'checkout_screen.dart';
import 'dashboard_screen.dart';
import 'history_screen.dart';
import 'products_screen.dart';
import 'staff/staff_dashboard_screen.dart';
import 'staff/staff_request_screen.dart';
import 'staff/staff_settings_screen.dart';

/// Wide layouts keep the original top nav pill bar; narrow layouts move the
/// same destinations into a bottom navigation bar so the app stays usable on
/// a phone.
const double _wideBreakpoint = 960;

class _Tab {
  _Tab(this.label, this.icon, this.builder, {this.inHeader = true});

  final String label;
  final IconData icon;
  final WidgetBuilder builder;
  final bool inHeader;
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  List<_Tab> adminTabs() => [
        _Tab('Dashboard', Icons.inventory_2, (_) => DashboardScreen(),
            inHeader: false),
        _Tab('Panel', Icons.dashboard_customize, (_) => AdminPanelScreen()),
        _Tab('Checkouts', Icons.shopping_cart_outlined, (_) => CheckoutScreen()),
        _Tab('Product', Icons.sell_outlined, (_) => ProductsScreen()),
        _Tab('History', Icons.history, (_) => HistoryScreen()),
      ];

  List<_Tab> staffTabs() => [
        _Tab('Inventory', Icons.inventory_2, (_) => StaffDashboardScreen()),
        _Tab(
          'Request',
          Icons.mark_email_read_outlined,
          (_) => StaffRequestScreen(),
        ),
        _Tab('Settings', Icons.settings_outlined, (_) => StaffSettingsScreen()),
      ];

  List<_Tab> get _tabs {
    final app = context.read<AppState>();
    return app.isAdmin ? adminTabs() : staffTabs();
  }

  void _select(int index) {
    final tabs = _tabs;
    if (index < 0 || index >= tabs.length || index == _index) return;
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    final index = _index < tabs.length ? _index : 0;
    final wide = MediaQuery.sizeOf(context).width >= _wideBreakpoint;

    return Scaffold(
      backgroundColor: AppColors.loginBackdrop,
      body: Stack(
        children: [
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Padding(
                  padding: wide
                      ? const EdgeInsets.symmetric(horizontal: 24, vertical: 32)
                      : const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  child: _AppFrame(
                    child: Column(
                      children: [
                        _Header(
                          wide: wide,
                          tabs: tabs,
                          index: index,
                          onSelect: _select,
                          onHome: () => _select(0),
                        ),
                        Expanded(
                          child: KeyedSubtree(
                            key: ValueKey('$index-${tabs[index].label}'),
                            child: tabs[index].builder(context),
                          ),
                        ),
                        const SleepyDevsCopyright(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const _ToastHost(),
        ],
      ),
      bottomNavigationBar:
          wide ? null : _BottomNav(tabs: tabs, index: index, onSelect: _select),
    );
  }
}

/// `#d9d9d8` frame with the two decorative blobs from `.app-frame:before` and
/// `.app-frame:after`.
class _AppFrame extends StatelessWidget {
  const _AppFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(color: AppColors.frame),
      child: Stack(
        children: [
          Positioned(
            left: -90,
            top: -178,
            child: Container(
              width: 420,
              height: 310,
              decoration: const BoxDecoration(
                color: AppColors.frameTop,
                borderRadius: BorderRadius.only(
                  bottomRight: Radius.circular(240),
                ),
              ),
            ),
          ),
          Positioned(
            right: -110,
            top: 115,
            child: Opacity(
              opacity: .78,
              child: Container(
                width: 380,
                height: 230,
                decoration: const BoxDecoration(
                  color: AppColors.frameBlob,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.wide,
    required this.tabs,
    required this.index,
    required this.onSelect,
    required this.onHome,
  });

  final bool wide;
  final List<_Tab> tabs;
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final business = app.activeBusiness;
    final pills = [
      for (var i = 0; i < tabs.length; i++)
        if (tabs[i].inHeader)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: _NavPill(
              label: tabs[i].label,
              active: index == i,
              onTap: () => onSelect(i),
            ),
          ),
    ];

    return Container(
      height: wide ? 87 : 64,
      margin: wide
          ? const EdgeInsets.symmetric(horizontal: 28)
          : const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.headerRule)),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: onHome,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BrandSeal(
                    name: business?.name ?? 'Inventory',
                    accent: business?.accent ?? '',
                  ),
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 220 : 120),
                    child: Text(
                      business?.name ?? 'Inventory',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          if (wide) ...pills,
          if (wide) const SizedBox(width: 6),
          _BusinessSwitcher(compact: !wide),
          const SizedBox(width: 8),
          _LogoutButton(iconOnly: !wide),
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              if (app.isAdmin) {
                AdminPanelScreen.initialView = 'settingsView';
                for (var i = 0; i < tabs.length; i++) {
                  if (tabs[i].label == 'Panel') onSelect(i);
                }
              } else {
                for (var i = 0; i < tabs.length; i++) {
                  if (tabs[i].label == 'Settings') onSelect(i);
                }
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: AvatarBadge(
                label: initials(app.profile.name),
                photo: app.profile.photo,
                size: 28,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavPill extends StatelessWidget {
  const _NavPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.orange : AppColors.gold,
      borderRadius: BorderRadius.circular(19),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        child: Container(
          height: 35,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _BusinessSwitcher extends StatelessWidget {
  const _BusinessSwitcher({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final show = app.isAdmin || app.businesses.length > 1;
    if (!show || app.businesses.isEmpty) return const SizedBox.shrink();

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: compact ? 120 : 190),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: app.activeBusinessId,
          isExpanded: true,
          items: [
            for (final business in app.businesses)
              DropdownMenuItem(
                value: business.id,
                child: Text(
                  business.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.ink),
                ),
              ),
          ],
          onChanged: (value) async {
            if (value == null || value == app.activeBusinessId) return;
            final error = await app.switchBusiness(value);
            if (error != null) {
              app.notify(error);
              return;
            }
            final name = app.activeBusiness?.name ?? 'that business';
            app.notify('Switched to $name');
          },
        ),
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  const _LogoutButton({required this.iconOnly});

  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    if (iconOnly) {
      return IconButton(
        tooltip: 'Log out',
        onPressed: app.logout,
        icon:
            const Icon(Icons.logout, size: 17, color: AppColors.softButtonInk),
        style: IconButton.styleFrom(
          backgroundColor: AppColors.softButton,
          side: const BorderSide(color: AppColors.softButtonBorder),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      );
    }
    return AppButton(label: 'Log out', onPressed: app.logout);
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.tabs,
    required this.index,
    required this.onSelect,
  });

  final List<_Tab> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.frame,
        border: Border(top: BorderSide(color: AppColors.headerRule)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onSelect(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          tabs[i].icon,
                          size: 19,
                          color:
                              index == i ? AppColors.orange : AppColors.softButtonInk,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          tabs[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight:
                                index == i ? FontWeight.w700 : FontWeight.w500,
                            color: index == i
                                ? AppColors.orangeDark
                                : AppColors.softButtonInk,
                          ),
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
}

/// Floating status message matching `.toast` in the original stylesheet.
class _ToastHost extends StatefulWidget {
  const _ToastHost();

  @override
  State<_ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<_ToastHost> {
  int _shownSeq = -1;
  String _message = '';
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.toastSequence != _shownSeq) {
      _shownSeq = app.toastSequence;
      _message = app.toastMessage;
      if (_message.isNotEmpty) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _show());
      }
    }

    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          offset: _visible ? Offset.zero : const Offset(0, .35),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: _visible ? 1 : 0,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width - 28,
                ),
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 11),
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _show() async {
    setState(() => _visible = true);
    await Future<void>.delayed(const Duration(milliseconds: 2600));
    if (!mounted) return;
    setState(() => _visible = false);
  }
}
