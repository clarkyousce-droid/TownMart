import 'dart:convert' show base64Decode;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Circular business seal (`.brand-seal`): initials on the business accent
/// colour with the cream ring from the original design.
class BrandSeal extends StatelessWidget {
  const BrandSeal({
    super.key,
    required this.name,
    this.accent = '',
    this.size = 34,
  });

  final String name;
  final String accent;
  final double size;

  static Color colorOf(String accent) {
    final value = accent.replaceFirst('#', '');
    if (value.length != 6) return AppColors.brandSeal;
    final parsed = int.tryParse(value, radix: 16);
    if (parsed == null) return AppColors.brandSeal;
    return Color(0xFF000000 | parsed);
  }

  String get _initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'IN';
    if (parts.length == 1) {
      final word = parts.first;
      return (word.length >= 2 ? word.substring(0, 2) : word).toUpperCase();
    }
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colorOf(accent),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFF7EEDC), width: size * 0.088),
        boxShadow: const [
          BoxShadow(color: Color(0xFF8B6A32), spreadRadius: 1),
        ],
      ),
      child: Text(
        _initials,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.3,
          fontWeight: FontWeight.w800,
          letterSpacing: .2,
        ),
      ),
    );
  }
}

class SleepyDevsCopyright extends StatelessWidget {
  const SleepyDevsCopyright({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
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
            const Text('© 2026 SleepyDevs', style: TextStyle(fontSize: 9)),
          ],
        ),
      );
}

/// Rounded avatar circle used for the profile pill and account rows.
class AvatarBadge extends StatelessWidget {
  const AvatarBadge({
    super.key,
    required this.label,
    this.photo = '',
    this.size = 28,
    this.background,
    this.foreground,
  });

  final String label;
  final String photo;
  final double size;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final bg = background ?? AppColors.soft;
    final fg = foreground ?? AppColors.ink;
    if (photo.isNotEmpty) {
      return ClipOval(
        child: Image.memory(
          _decode(photo),
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: size * 0.42,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  static Uint8List _decode(String value) {
    final comma = value.indexOf(',');
    final raw = comma >= 0 ? value.substring(comma + 1) : value;
    return base64Decode(raw);
  }
}
