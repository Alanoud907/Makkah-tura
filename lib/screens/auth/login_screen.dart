import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/user_session.dart';

import 'register_screen.dart';
import '../visitor/visitor_type_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;

  bool get _isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get _textDirection =>
      _isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    final messenger = ScaffoldMessenger.of(context);

    messenger.hideCurrentSnackBar();

    messenger.showSnackBar(
      SnackBar(
        content: Directionality(
          textDirection: _textDirection,
          child: Text(
            message,
            textAlign: _isArabic ? TextAlign.right : TextAlign.left,
          ),
        ),
      ),
    );
  }

  Future<void> _login() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _showMessage('login_validation'.tr());
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final result = await AuthService.login(email: email, password: password);

      final user = Map<String, dynamic>.from(result['user'] ?? {});

      UserSession.setUser(
        id: int.parse(user['id'].toString()),
        name: user['name']?.toString() ?? '',
        email: user['email']?.toString() ?? '',
        userType: user['user_type']?.toString() ?? 'غير محدد',
      );

      if (!mounted) return;

      _showMessage('login_success'.tr());

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const VisitorTypeScreen()),
      );
    } catch (e) {
      if (!mounted) return;

      String message = e.toString();

      if (message.startsWith('Exception: ')) {
        message = message.replaceFirst('Exception: ', '');
      }

      _showMessage(message);
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _goToRegister() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const RegisterScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: _textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F7F2),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 25),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 35),

                // =========================
                // الشعار
                // =========================
                Center(
                  child: Container(
                    width: 95,
                    height: 95,
                    decoration: BoxDecoration(
                      color: const Color(0xFF287D5A),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: const Icon(
                      Icons.location_on_rounded,
                      color: Color(0xFFD8B45A),
                      size: 55,
                    ),
                  ),
                ),

                const SizedBox(height: 25),

                // =========================
                // العنوان
                // =========================
                Text(
                  'login_welcome'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF287D5A),
                  ),
                ),

                const SizedBox(height: 10),

                Text(
                  'login_subtitle'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF777777),
                  ),
                ),

                const SizedBox(height: 45),

                // =========================
                // البريد الإلكتروني
                // =========================
                Text(
                  'email'.tr(),
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333),
                  ),
                ),

                const SizedBox(height: 8),

                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: ui.TextDirection.ltr,
                  decoration: InputDecoration(
                    hintText: 'email'.tr(),
                    hintStyle: const TextStyle(color: Color(0xFFAAAAAA)),
                    prefixIcon: const Icon(
                      Icons.email_outlined,
                      color: Color(0xFF287D5A),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(
                        color: Color(0xFF287D5A),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                // =========================
                // كلمة المرور
                // =========================
                Text(
                  'password'.tr(),
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF333333),
                  ),
                ),

                const SizedBox(height: 8),

                TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textDirection: ui.TextDirection.ltr,
                  decoration: InputDecoration(
                    hintText: 'password'.tr(),
                    hintStyle: const TextStyle(color: Color(0xFFAAAAAA)),
                    prefixIcon: const Icon(
                      Icons.lock_outline_rounded,
                      color: Color(0xFF287D5A),
                    ),
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: const Color(0xFF777777),
                      ),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                      borderSide: const BorderSide(
                        color: Color(0xFF287D5A),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // =========================
                // نسيت كلمة المرور
                // =========================
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: () {
                      _showMessage('forgot_password_later'.tr());
                    },
                    child: Text(
                      'forgot_password'.tr(),
                      style: const TextStyle(
                        color: Color(0xFF287D5A),
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 15),

                // =========================
                // تسجيل الدخول
                // =========================
                SizedBox(
                  height: 55,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _login,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF287D5A),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFF9BC4B2),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'login'.tr(),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 25),

                // =========================
                // إنشاء حساب
                // =========================
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'no_account'.tr(),
                      style: const TextStyle(color: Color(0xFF666666)),
                    ),
                    TextButton(
                      onPressed: _goToRegister,
                      child: Text(
                        'register'.tr(),
                        style: const TextStyle(
                          color: Color(0xFF287D5A),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
