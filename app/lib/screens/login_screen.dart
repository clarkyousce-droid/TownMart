import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../state/app_controller.dart';
import '../widgets/common.dart';

/// Login portal, ported from `index.html` + the `.login-*` styles.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _staffMode = false;
  bool _showPassword = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final error = await widget.controller.login(
      username: _usernameController.text,
      password: _passwordController.text,
      role: _staffMode ? 'Staff' : 'Admin',
    );

    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (error != null) {
        _error = error;
        _passwordController.clear();
      }
    });
  }

  void _setMode(bool staff) {
    setState(() {
      _staffMode = staff;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.loginBg,
      resizeToAvoidBottomInset: true,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 820;
          final height = constraints.maxHeight;
          final panelWidth = wide
              ? (constraints.maxWidth * 0.45).clamp(430.0, 520.0)
              : constraints.maxWidth;
          final panelHeight = wide ? height - 48 : (height * 0.62).clamp(360.0, height);

          return Stack(
            fit: StackFit.expand,
            children: [
              // Illustration backdrop.
              ColoredBox(
                color: const Color(0xFFf4ddc5),
                child: Image.asset(
                  'assets/formalpic.jpg',
                  fit: BoxFit.cover,
                  alignment: wide ? const Alignment(0, -0.06) : Alignment.center,
                  errorBuilder: (_, __, ___) => const ColoredBox(
                    color: Color(0xFFf4ddc5),
                  ),
                ),
              ),
              // Orange topline.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 48,
                child: ColoredBox(color: AppColors.loginTopline),
              ),
              // Curved form panel.
              Positioned(
                left: 0,
                top: 48,
                width: panelWidth,
                height: panelHeight,
                child: _buildPanel(wide),
              ),
              // Hand-written caption.
              Positioned(
                right: 22,
                bottom: 17,
                child: Text(
                  'A little shop full of good things.',
                  style: TextStyle(
                    color: const Color(0xFF6f3e2b),
                    fontFamily: 'Georgia',
                    fontSize: wide ? 12 : 10,
                    fontStyle: FontStyle.italic,
                    shadows: const [
                      Shadow(color: Color(0x88ffffff), offset: Offset(0, 1)),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPanel(bool wide) {
    return Container(
      padding: EdgeInsets.only(
        left: panelPadding(wide, 0.08),
        right: panelPadding(wide, 0.11),
        top: 32,
        bottom: 32,
      ),
      decoration: BoxDecoration(
        color: AppColors.loginPanel,
        borderRadius: BorderRadius.only(
          topRight: Radius.elliptical(300, 260),
          bottomRight: Radius.elliptical(300, 260),
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Eyebrow('Portal'),
                const SizedBox(height: 7),
                Text(
                  _staffMode ? 'Staff sign in' : 'Welcome back!',
                  style: const TextStyle(
                    fontSize: 23,
                    letterSpacing: 0.4,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _staffMode
                      ? 'Sign in with the staff username and password assigned by your administrator.'
                      : 'Sign in to manage your store inventory.',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF77716b)),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _ModeButton(
                        label: 'Admin login',
                        active: !_staffMode,
                        onTap: () => _setMode(false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ModeButton(
                        label: 'Staff login',
                        active: _staffMode,
                        onTap: () => _setMode(true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 23),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 23, vertical: 22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0c59371a),
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel('Username'),
                      _textField(
                        controller: _usernameController,
                        hint: 'Enter your username',
                        autofill: const [AutofillHints.username],
                        onSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: 12),
                      _fieldLabel('Password'),
                      _textField(
                        controller: _passwordController,
                        hint: 'Enter your password',
                        obscure: !_showPassword,
                        autofill: const [AutofillHints.password],
                        onSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: Checkbox(
                              value: _showPassword,
                              onChanged: (value) => setState(
                                () => _showPassword = value ?? false,
                              ),
                              activeColor: AppColors.orange,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Text(
                            'Show password',
                            style:
                                TextStyle(fontSize: 10, color: Color(0xFF716c67)),
                          ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _error!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFb52d28),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 34,
                        child: AppButton(
                          label: _submitting
                              ? 'SIGNING IN...'
                              : (_staffMode ? 'STAFF LOGIN' : 'ADMIN LOGIN'),
                          variant: AppButtonVariant.primary,
                          onPressed: _submitting ? null : _submit,
                          expanded: true,
                          height: 34,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Center(
                        child: Text(
                          'Forgot Password?',
                          style: TextStyle(
                            fontSize: 9,
                            color: AppColors.orangeDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double panelPadding(bool wide, double ratio) =>
      wide ? 340 * ratio : 28;

  Widget _fieldLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(
          text,
          style: const TextStyle(fontSize: 10, color: Color(0xFF716c67)),
        ),
      );

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    bool obscure = false,
    List<String>? autofill,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      autofillHints: autofill,
      onSubmitted: onSubmitted,
      style: const TextStyle(fontSize: 12, color: AppColors.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 10, color: Color(0xFF9a9791)),
        filled: true,
        fillColor: const Color(0xFFf1f0ef),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: const BorderSide(color: Color(0xFFdedbd8)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: const BorderSide(color: Color(0xFFdedbd8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: const BorderSide(color: Color(0xFFdc8a46), width: 1.3),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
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
      color: active ? AppColors.orange : const Color(0xFFdededc),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: active ? AppColors.orange : const Color(0xFFd6cec3),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : const Color(0xFF64594d),
            ),
          ),
        ),
      ),
    );
  }
}
