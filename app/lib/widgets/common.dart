import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/utils.dart';

// ---------------------------------------------------------------- utilities

/// Parses `#rrggbb` (or `#rgb`) hex colours used by business accents.
Color hexColor(String? value, {Color fallback = AppColors.green}) {
  if (value == null || value.isEmpty) return fallback;
  var text = value.trim();
  if (text.startsWith('#')) text = text.substring(1);
  if (text.length == 3) {
    text = text.split('').map((c) => '$c$c').join();
  }
  if (text.length != 6) return fallback;
  final parsed = int.tryParse(text, radix: 16);
  if (parsed == null) return fallback;
  return Color(0xFF000000 | parsed);
}

/// Builds an [ImageProvider] from the data-URLs the photo pickers produce.
ImageProvider? photoProvider(String? source) {
  if (source == null || source.isEmpty) return null;
  if (source.startsWith('data:')) {
    final comma = source.indexOf(',');
    if (comma < 0) return null;
    try {
      return MemoryImage(base64Decode(source.substring(comma + 1)));
    } catch (_) {
      return null;
    }
  }
  if (source.startsWith('http://') || source.startsWith('https://')) {
    return NetworkImage(source);
  }
  if (source.startsWith('assets/')) return AssetImage(source);
  return null;
}

/// Shows the dark pill toast used throughout the web app.
void showAppToast(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message, style: const TextStyle(fontSize: 12)),
      backgroundColor: AppColors.ink,
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      duration: const Duration(milliseconds: 2600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.only(left: 14, right: 14, bottom: 22),
    ),
  );
}

class ExpiryDateField extends StatelessWidget {
  const ExpiryDateField({super.key, required this.value, required this.onChanged, this.label = 'Expiry date'});

  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () async {
          final today = DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: value ?? today,
            firstDate: DateTime(today.year, today.month, today.day),
            lastDate: DateTime(today.year + 20),
            helpText: 'Choose the product expiry date',
          );
          if (picked != null) onChanged(picked);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
          ),
          child: Text(
            value == null
                ? 'Choose date'
                : '${value!.year.toString().padLeft(4, '0')}-${value!.month.toString().padLeft(2, '0')}-${value!.day.toString().padLeft(2, '0')}',
            style: TextStyle(fontSize: 12, color: value == null ? AppColors.muted : AppColors.ink),
          ),
        ),
      );
}

// ------------------------------------------------------------------- brand

/// Circular "TM" seal used in headers and the splash screen.
class BrandSeal extends StatelessWidget {
  const BrandSeal({super.key, this.size = 34, this.accent, this.label = 'TM'});

  final double size;
  final String? accent;
  final String label;

  @override
  Widget build(BuildContext context) {
    final background = accent?.isNotEmpty == true
        ? hexColor(accent)
        : const Color(0xFF74984a);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFf7eedc), width: max(1, size * 0.085)),
        boxShadow: const [
          BoxShadow(color: Color(0xFF8b6a32), spreadRadius: 1, blurRadius: 0),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: max(8, size * 0.29),
        ),
      ),
    );
  }
}

/// Seal + business name, matching `.brand`.
class Brand extends StatelessWidget {
  const Brand({
    super.key,
    required this.name,
    this.accent,
    this.fontSize = 16,
    this.onTap,
  });

  final String name;
  final String? accent;
  final double fontSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandSeal(accent: accent),
            const SizedBox(width: 10),
            Text(
              name,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: fontSize,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small team credit used at the bottom of app shells and control panels.
class SleepyDevsCopyright extends StatelessWidget {
  const SleepyDevsCopyright({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ClipOval(
              child: Image.asset(
                'assets/sleepydevs-coding-cat-logo.png',
                width: 24,
                height: 24,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(width: 24, height: 24),
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              '© 2026 SleepyDevs',
              style: TextStyle(fontSize: 9, color: AppColors.muted),
            ),
          ],
        ),
      );
}

// ------------------------------------------------------------------ buttons

enum AppButtonVariant { primary, soft, remove, cancel, solidRemove, gold }

/// Pill button matching `.button` + its variants.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = AppButtonVariant.soft,
    this.expanded = false,
    this.height,
    this.fontSize = 10,
    this.padding = const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
    this.leading,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool expanded;
  final double? height;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final colors = _palette(variant);

    final child = Container(
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(18),
        border: colors.border == null
            ? null
            : Border.all(color: colors.border!, width: 1),
      ),
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 5)],
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.foreground,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ],
      ),
    );

    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(18),
          child: child,
        ),
      ),
    );
  }

  _ButtonColors _palette(AppButtonVariant variant) {
    switch (variant) {
      case AppButtonVariant.primary:
        return const _ButtonColors(AppColors.orange, Colors.white, null);
      case AppButtonVariant.gold:
        return const _ButtonColors(AppColors.gold, Colors.white, null);
      case AppButtonVariant.soft:
        return const _ButtonColors(
          Color(0xFFececea),
          Color(0xFF777777),
          Color(0xFFc2c2bf),
        );
      case AppButtonVariant.remove:
        return const _ButtonColors(
          Color(0xFFf5eded),
          Color(0xFFc33832),
          Color(0xFFe4a6a1),
        );
      case AppButtonVariant.cancel:
        return const _ButtonColors(
          Colors.white,
          Color(0xFFd62e2b),
          Color(0xFFe94a43),
        );
      case AppButtonVariant.solidRemove:
        return const _ButtonColors(Color(0xFFd72f2f), Colors.white, null);
    }
  }
}

class _ButtonColors {
  const _ButtonColors(this.background, this.foreground, this.border);
  final Color background;
  final Color foreground;
  final Color? border;
}

// ------------------------------------------------------------------ controls

/// Rounded search input matching `.search-control`.
class SearchControl extends StatelessWidget {
  const SearchControl({
    super.key,
    required this.controller,
    this.hint = 'Search',
    this.width,
    this.height = 29,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final double? width;
  final double height;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width ?? 155,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFececeb),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFbdbdbb)),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, size: 13, color: Color(0xFF777777)),
          const SizedBox(width: 5),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: const TextStyle(fontSize: 10, color: AppColors.ink),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: hint,
                hintStyle:
                    const TextStyle(fontSize: 10, color: Color(0xFF777777)),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded select matching the filter dropdowns.
class PillSelect<T> extends StatelessWidget {
  const PillSelect({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.width,
    this.height = 29,
    this.background = const Color(0xFFe8e8e7),
    this.borderColor = const Color(0xFFbdbdbb),
    this.style = const TextStyle(fontSize: 10, color: Color(0xFF666666)),
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final double? width;
  final double height;
  final Color background;
  final Color borderColor;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borderColor),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          items: items,
          onChanged: onChanged,
          isExpanded: width == null,
          style: style,
          icon: const Icon(Icons.keyboard_arrow_down,
              size: 16, color: Color(0xFF666666)),
          dropdownColor: background,
        ),
      ),
    );
  }
}

/// Rounded checkbox-style select used in table headers and product cards.
class AppCheckbox extends StatelessWidget {
  const AppCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.tristate = false,
    this.label,
  });

  final bool? value;
  final ValueChanged<bool?>? onChanged;
  final bool tristate;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!(value ?? false)),
      borderRadius: BorderRadius.circular(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: Checkbox(
              value: value,
              tristate: tristate,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              activeColor: const Color(0xFFd96c20),
              side: const BorderSide(color: Color(0xFF9a9a97)),
            ),
          ),
          if (label != null) ...[
            const SizedBox(width: 4),
            Text(label!,
                style:
                    const TextStyle(fontSize: 9, color: Color(0xFF74675b))),
          ],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- badges

/// `Active` / `Low stock` / `Out of stock` pill.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, this.tone = _Tone.ok});

  final String label;
  final _Tone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      _Tone.ok => (AppColors.badgeOkBg, AppColors.badgeOkFg),
      _Tone.low => (AppColors.badgeLowBg, AppColors.badgeLowFg),
      _Tone.out => (AppColors.badgeOutBg, AppColors.badgeOutFg),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

enum _Tone { ok, low, out }

/// Convenience constructor for product stock status.
StatusBadge stockStatusBadge(int quantity, int threshold) {
  if (quantity == 0) return const StatusBadge(label: 'Out of stock', tone: _Tone.out);
  if (quantity <= threshold) return StatusBadge(label: 'Low stock', tone: _Tone.low);
  return const StatusBadge(label: 'Active');
}

// ------------------------------------------------------------------ avatar

/// Initials-or-photo circle matching `.profile-avatar`.
class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    this.name,
    this.photo,
    this.size = 30,
    this.background = AppColors.avatarBg,
    this.foreground = AppColors.avatarFg,
    this.fontSize,
  });

  final String? name;
  final String? photo;
  final double size;
  final Color background;
  final Color foreground;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final provider = photoProvider(photo);
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: provider != null
          ? Image(
              image: provider,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _initials(),
            )
          : _initials(),
    );
  }

  Widget _initials() {
    return Text(
      initials(name),
      style: TextStyle(
        color: foreground,
        fontWeight: FontWeight.w800,
        fontSize: fontSize ?? max(9, size * 0.34),
      ),
    );
  }
}

// ------------------------------------------------------------------- empty

/// Centred empty state used across list screens.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
    this.iconColor = const Color(0xFFb86d37),
    this.iconBackground = const Color(0xFFece3d8),
    this.compact = false,
  });

  final String title;
  final String message;
  final IconData icon;
  final Widget? action;
  final Color iconColor;
  final Color iconBackground;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 24 : 38, horizontal: 15),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 22, color: iconColor),
          ),
          const SizedBox(height: 13),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: Color(0xFF777777)),
          ),
          if (action != null) ...[const SizedBox(height: 13), action!],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ header

/// One top-level navigation pill.
class NavPill extends StatelessWidget {
  const NavPill({
    super.key,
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
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// Business switcher + logout, injected into headers by `addAppChrome`.
class ContextControls extends StatelessWidget {
  const ContextControls({
    super.key,
    required this.businesses,
    required this.activeBusinessId,
    required this.onSwitch,
    required this.onLogout,
    this.onConfirmSwitch,
  });

  final List<BusinessOption> businesses;
  final String activeBusinessId;
  final ValueChanged<String> onSwitch;
  final VoidCallback onLogout;
  final Future<bool> Function(String businessId)? onConfirmSwitch;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (businesses.length > 1)
          Container(
            constraints: const BoxConstraints(maxWidth: 180),
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFfffaf4),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFc7b9a6)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: businesses.any((b) => b.id == activeBusinessId)
                    ? activeBusinessId
                    : null,
                isExpanded: true,
                style: const TextStyle(fontSize: 11, color: AppColors.ink),
                icon: const Icon(Icons.arrow_drop_down, size: 18),
                items: [
                  for (final business in businesses)
                    DropdownMenuItem(
                      value: business.id,
                      child: Text(
                        '${business.name} ▼',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) async {
                  if (value == null || value == activeBusinessId) return;
                  if (onConfirmSwitch != null) {
                    final ok = await onConfirmSwitch!(value);
                    if (!ok) return;
                  }
                  onSwitch(value);
                },
              ),
            ),
          ),
        const SizedBox(width: 8),
        AppButton(label: 'Log out', onPressed: onLogout),
      ],
    );
  }
}

class BusinessOption {
  const BusinessOption({required this.id, required this.name});
  final String id;
  final String name;
}

/// Header used by the dashboard, products, checkout, and history screens.
class AppHeader extends StatelessWidget {
  const AppHeader({
    super.key,
    required this.brandName,
    this.accent,
    required this.onBrandTap,
    required this.navItems,
    required this.selectedIndex,
    required this.onSelect,
    this.onProfile,
    this.avatar,
    this.controls,
    this.height = 87,
    this.margin = const EdgeInsets.symmetric(horizontal: 28),
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.brandFontSize = 16,
  });

  final String brandName;
  final String? accent;
  final VoidCallback onBrandTap;
  final List<String> navItems;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  /// When null the profile avatar pill is omitted (staff navigation).
  final VoidCallback? onProfile;
  final Widget? avatar;
  final Widget? controls;

  final double height;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  final double brandFontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      margin: margin,
      padding: padding,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFb5b6b1))),
      ),
      child: Row(
        children: [
          Brand(
            name: brandName,
            accent: accent,
            fontSize: brandFontSize,
            onTap: onBrandTap,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (var i = 0; i < navItems.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    NavPill(
                      label: navItems[i],
                      active: i == selectedIndex,
                      onTap: () => onSelect(i),
                    ),
                  ],
                  const SizedBox(width: 10),
                  if (onProfile != null)
                    InkWell(
                      onTap: onProfile,
                      borderRadius: BorderRadius.circular(19),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: avatar ?? const SizedBox(width: 30, height: 30),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (controls != null) ...[const SizedBox(width: 12), controls!],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- decorations

/// The two decorative shapes behind `.app-frame`.
class FrameBackground extends StatelessWidget {
  const FrameBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            Positioned(
              left: -90,
              top: -178,
              width: 420,
              height: 318,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFe4e4e3),
                  borderRadius: const BorderRadius.only(
                    bottomRight: Radius.circular(235),
                  ),
                ),
              ),
            ),
            Positioned(
              right: -110,
              top: 115,
              width: 380,
              height: 230,
              child: Opacity(
                opacity: 0.78,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xFFcdd2b8),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `eyebrow` label above headings.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 10,
        letterSpacing: 1.45,
        fontWeight: FontWeight.w800,
        color: color ?? AppColors.orangeDark,
      ),
    );
  }
}

/// The little shelf illustration used by the empty inventory states.
class EmptyShelf extends StatelessWidget {
  const EmptyShelf({super.key, this.plus = true});

  final bool plus;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 76,
      height: 61,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 18,
            bottom: 8,
            width: 42,
            height: 43,
            child: CustomPaint(
              painter: _EmptyBoxPainter(),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 8,
            child: Container(color: const Color(0xFFbd7542)),
          ),
          if (plus)
            Positioned(
              right: -3,
              top: -7,
              child: Container(
                width: 23,
                height: 23,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Color(0xFF759252),
                  shape: BoxShape.circle,
                  border: Border.fromBorderSide(
                    BorderSide(color: Color(0xFFeeeeee), width: 2),
                  ),
                ),
                child: const Text(
                  '＋',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyBoxPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = const Color(0xFFf3bb75);
    final stroke = Paint()
      ..color = const Color(0xFFaf6036)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      const Radius.circular(4),
    );
    canvas.drawRRect(rect, fill);
    canvas.drawRRect(rect, stroke);
    canvas.drawLine(
      const Offset(16, 0),
      Offset(16, size.height),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
