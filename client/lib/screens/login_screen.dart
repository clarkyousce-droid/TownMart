import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/app_state.dart';
import '../widgets/brand.dart';

/// Login portal: right-side illustration, left curved gray panel with mode
/// switch, and the white login form.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final FocusNode _passwordFocus = FocusNode();

  bool _isStaff = false;
  bool _busy = false;
  bool _passwordVisible = false;
  String _error = '';

  String get _submitLabel => _isStaff ? 'STAFF LOGIN' : 'ADMIN LOGIN';
  String get _heading => _isStaff ? 'Staff sign in' : 'Welcome back!';
  String get _intro =>
      _isStaff
          ? 'Sign in with the staff username and password assigned by your '
              'administrator.'
          : 'Sign in to manage your store inventory.';

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width.clamp(430.0, 1120.0);
    final height = MediaQuery.sizeOf(context).height.clamp(570.0, 700.0);
    final panelWidth = (width * 0.45).clamp(430.0, 1120.0).toDouble();
    final radius = Radius.elliptical(panelWidth * 0.55, height * 0.5);

    return Scaffold(
      backgroundColor: AppColors.loginBackdrop,
      body: Center(
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: AppColors.loginOrange,
            border: Border.all(color: Color(0xFF38302A), width: 1.4),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 48,
                child: ColoredBox(color: AppColors.orange),
              ),
              Positioned(
                top: 48,
                left: 0,
                right: 0,
                bottom: 0,
                child: Image.asset(
                  'assets/cafe-inventory-illustration.jpeg',
                  fit: BoxFit.cover,
                ),
              ),
              const Positioned(
                right: 8,
                bottom: 8,
                child: SleepyDevsCopyright(),
              ),
              Positioned(
                top: 48,
                left: 0,
                bottom: 0,
                width: panelWidth,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(24, 34, 24, 28),
                  decoration: BoxDecoration(
                    color: AppColors.loginPanel,
                    borderRadius:
                        BorderRadius.only(topRight: radius, bottomRight: radius),
                  ),
                  child: _LoginPanel(
                    heading: _heading,
                    intro: _intro,
                    isStaff: _isStaff,
                    busy: _busy,
                    error: _error,
                    submitLabel: _submitLabel,
                    passwordVisible: _passwordVisible,
                    onToggleMode: () =>
                        setState(() => _isStaff = !_isStaff),
                    onSubmit: () => _signIn(),
                    onFocusPassword: _passwordFocus.requestFocus,
                    onTogglePassword: () =>
                        setState(() => _passwordVisible = !_passwordVisible),
                    username: _username,
                    password: _password,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _signIn() async {
    if (_busy) return;
    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'Enter your username and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    final app = context.read<AppState>();
    final error = await app.login(
      username: username,
      password: password,
      loginRole: _isStaff ? 'Staff' : 'Admin',
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (error != null) _error = error;
    });
  }
}

class _LoginPanel extends StatelessWidget {
  const _LoginPanel({
    required this.heading,
    required this.intro,
    required this.isStaff,
    required this.busy,
    required this.error,
    required this.submitLabel,
    required this.passwordVisible,
    required this.onToggleMode,
    required this.onSubmit,
    required this.onFocusPassword,
    required this.onTogglePassword,
    required this.username,
    required this.password,
  });

  final String heading;
  final String intro;
  final bool isStaff;
  final bool busy;
  final String error;
  final String submitLabel;
  final bool passwordVisible;
  final VoidCallback onToggleMode;
  final VoidCallback onSubmit;
  final VoidCallback onFocusPassword;
  final VoidCallback onTogglePassword;
  final TextEditingController username;
  final TextEditingController password;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          style: const TextStyle(
            fontSize: 23,
            letterSpacing: 0.4,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          intro,
          style: const TextStyle(fontSize: 12, color: Color(0xFF77716B)),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Admin login',
                active: !isStaff,
                onPressed: onToggleMode,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppButton(
                label: 'Staff login',
                active: isStaff,
                onPressed: onToggleMode,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.all(Radius.circular(10)),
            boxShadow: [BoxShadow(color: Color(0x0C59371A))],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 23, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _LoginLabel('Username'),
              const SizedBox(height: 5),
              TextField(
                controller: username,
                onSubmitted: (_) => onFocusPassword(),
                keyboardType: TextInputType.text,
                autofillHints: const [AutofillHints.username],
                style: const TextStyle(fontSize: 10, color: AppColors.ink),
                decoration: const InputDecoration(
                  hintText: 'Enter your username',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFFDEDBD8)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _LoginLabel('Password'),
              const SizedBox(height: 5),
              TextField(
                controller: password,
                obscureText: !passwordVisible,
                onSubmitted: (_) => onSubmit(),
                keyboardType: TextInputType.text,
                autofillHints: const [AutofillHints.password],
                style: const TextStyle(fontSize: 10, color: AppColors.ink),
                decoration: InputDecoration(
                  hintText: 'Enter your password',
                  isDense: true,
                  border: const OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFFDEDBD8)),
                  ),
                  suffix: IconButton(
                    icon: Icon(
                      passwordVisible ? Icons.visibility_off : Icons.visibility,
                      size: 16,
                      color: const Color(0xFF777777),
                    ),
                    onPressed: onTogglePassword,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 24),
                    visualDensity: const VisualDensity(horizontal: -3),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              if (error.isNotEmpty)
                Text(
                  error,
                  style: const TextStyle(fontSize: 11, color: AppColors.red),
                ),
              const SizedBox(height: 8),
              AppButton(
                label: busy ? 'SIGNING IN...' : submitLabel,
                variant: AppButtonVariant.primary,
                busy: busy,
                onPressed: busy ? null : onSubmit,
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Forgot Password?',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.orangeDark,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LoginLabel extends StatelessWidget {
  const _LoginLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 10,
        color: Color(0xFF716C67),
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
