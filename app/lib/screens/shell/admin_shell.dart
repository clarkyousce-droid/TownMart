import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';
import '../checkout_screen.dart';
import '../dashboard_screen.dart';
import '../history_screen.dart';
import '../panel/accounts_screen.dart';
import '../panel/reports_screen.dart';
import '../panel/requests_screen.dart';
import '../panel/settings_screen.dart';
import '../products_screen.dart';

/// Top-level admin destinations: the four header pills plus the brand link
/// that always returns to the dashboard.
enum AdminPage { dashboard, panel, checkout, products, history }

/// Sections of the control-panel sidebar, in display order.
enum PanelSection { accounts, requests, settings, reports }

/// Hosts every admin screen and owns the navigation between them.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  AdminPage _page = AdminPage.dashboard;
  PanelSection _section = PanelSection.accounts;

  void _go(AdminPage page) {
    if (_page == page) return;
    setState(() => _page = page);
  }

  void _openPanel(PanelSection section) {
    setState(() {
      _page = AdminPage.panel;
      _section = section;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    return Scaffold(
      backgroundColor: AppColors.canvasDark,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 760;
          final width =
              constraints.maxWidth > 1168 ? 1168.0 : constraints.maxWidth;
          final rawHeight =
              constraints.maxHeight - (narrow ? 16 : 64);
          final frameHeight = rawHeight < 420 ? 420.0 : rawHeight;
          return Center(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: narrow ? 8 : 24,
                vertical: narrow ? 8 : 32,
              ),
              child: SizedBox(
                width: width,
                height: frameHeight,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.frame,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: _page == AdminPage.panel
                            ? _buildPanel(controller, narrow)
                            : _buildAppPage(controller),
                      ),
                      const SleepyDevsCopyright(),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------- app pages

  Widget _buildAppPage(AppController controller) {
    return Column(
      children: [
        AppHeader(
          brandName: controller.activeBusiness.name,
          accent: controller.activeBusiness.accent,
          onBrandTap: () => _go(AdminPage.dashboard),
          navItems: const ['Panel', 'Checkouts', 'Product', 'History'],
          selectedIndex: switch (_page) {
            AdminPage.panel => 0,
            AdminPage.checkout => 1,
            AdminPage.products => 2,
            AdminPage.history => 3,
            AdminPage.dashboard => -1,
          },
          onSelect: (index) => _go(const [
            AdminPage.panel,
            AdminPage.checkout,
            AdminPage.products,
            AdminPage.history,
          ][index]),
          onProfile: () => _openPanel(PanelSection.settings),
          avatar: Avatar(
            name: controller.profile.name,
            photo: controller.profile.photo,
            size: 30,
          ),
          controls: _controls(controller),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: switch (_page) {
              AdminPage.dashboard =>
                DashboardScreen(onNavigate: (page) => _go(page)),
              AdminPage.checkout =>
                CheckoutScreen(onQrCheckout: () => _go(AdminPage.dashboard)),
              AdminPage.products => const ProductsScreen(),
              AdminPage.history => const HistoryScreen(),
              AdminPage.panel => const SizedBox.shrink(),
            },
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------------- panel

  Widget _buildPanel(AppController controller, bool narrow) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!narrow) SizedBox(width: 205, child: _sidebar(controller)),
        Expanded(child: _panelMain(controller, narrow)),
      ],
    );
  }

  Widget _sidebar(AppController controller) {
    const navStyle = TextStyle(
      fontSize: 12,
      color: Color(0xFF422c1b),
      fontWeight: FontWeight.w500,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 14),
      color: AppColors.sidebar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(
                name: controller.profile.name,
                photo: controller.profile.photo,
                size: 42,
                background: const Color(0xFFeee8df),
                foreground: const Color(0xFF88491f),
                fontSize: 12,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      controller.profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Administrator',
                      style: TextStyle(fontSize: 9, color: Color(0xFFffddb8)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 23),
          const Padding(
            padding: EdgeInsets.only(left: 7, bottom: 13),
            child: Text(
              'CONTROL PANEL',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.6,
                color: Color(0xFFffe0bd),
              ),
            ),
          ),
          _sidebarButton('♙', 'Accounts', PanelSection.accounts, navStyle),
          _sidebarButton('◉', 'Requests', PanelSection.requests, navStyle),
          _sidebarButton('⚙', 'Settings', PanelSection.settings, navStyle),
          _sidebarButton('▥', 'Reports', PanelSection.reports, navStyle),
          const Spacer(),
          InkWell(
            onTap: () => _go(AdminPage.dashboard),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.only(left: 8, right: 8, top: 13, bottom: 3),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFbc5e12))),
              ),
              child: const Text(
                '← Back to inventory',
                style: TextStyle(fontSize: 10, color: Color(0xFFffe5ca)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sidebarButton(
    String icon,
    String label,
    PanelSection section,
    TextStyle style,
  ) {
    final active = _section == section;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: active ? AppColors.sidebarActive : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: () => _openPanel(section),
          borderRadius: BorderRadius.circular(9),
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: active
                  ? Border.all(color: const Color(0xFFe79a1a))
                  : null,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 16,
                  child: Text(
                    icon,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, height: 1),
                  ),
                ),
                const SizedBox(width: 10),
                Text(label, style: style),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _panelMain(AppController controller, bool narrow) {
    return Container(
      padding: EdgeInsets.fromLTRB(narrow ? 14 : 22, 19, narrow ? 14 : 22, 24),
      decoration: const BoxDecoration(
        color: AppColors.frame,
        borderRadius: BorderRadius.horizontal(left: Radius.circular(16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (narrow)
                Row(
                  children: [
                    BrandSeal(size: 22, accent: controller.activeBusiness.accent),
                    const SizedBox(width: 7),
                    const Text(
                      'Town Mart',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              const Spacer(),
              _backDashboardButton(),
              const SizedBox(width: 12),
              _controls(controller),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: SingleChildScrollView(
                  child: switch (_section) {
                    PanelSection.accounts => const AccountsPanel(),
                    PanelSection.requests => const RequestsPanel(),
                    PanelSection.settings => const SettingsPanel(),
                    PanelSection.reports => const ReportsPanel(),
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _backDashboardButton() {
    return Material(
      color: const Color(0xFF625d5b),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: () => _go(AdminPage.dashboard),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 30,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: const Text(
            'Back to Dashboard',
            style: TextStyle(fontSize: 10, color: Colors.white),
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------- shared

  Widget _controls(AppController controller) {
    final businesses = [
      for (final business in controller.visibleBusinesses)
        BusinessOption(id: business.id, name: business.name),
    ];
    return ContextControls(
      businesses: businesses,
      activeBusinessId: controller.activeBusinessId,
      onSwitch: (businessId) async {
        final error = await controller.switchBusiness(businessId);
        if (!mounted) return;
        if (error != null) {
          showAppToast(context, error);
          return;
        }
        checkoutCart.clear();
        showAppToast(context, 'Switched to ${controller.activeBusiness.name}');
      },
      onConfirmSwitch: (businessId) => _confirmSwitch(controller),
      onLogout: controller.logout,
    );
  }

  /// The web app only warns when the checkout would be lost.
  Future<bool> _confirmSwitch(AppController controller) async {
    if (checkoutCart.count == 0) return true;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Switch business?'),
        content: const Text(
          'Switching businesses clears the current checkout. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    return proceed ?? false;
  }
}
