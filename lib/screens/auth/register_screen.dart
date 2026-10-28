// ============================================================================
// الملف: register_screen.dart
// الوظيفة: واجهة إنشاء حساب جديد.
// الأقسام/المسؤوليات الرئيسية:
// - التحقق من المدخلات
// - AuthService.register
// - رسالة النجاح والعودة للدخول
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

import '../../services/auth_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  bool get _isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get _textDirection =>
      _isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    // -------------------------------------
    // التحقق من البيانات
    // -------------------------------------

    if (name.isEmpty ||
        email.isEmpty ||
        password.isEmpty ||
        confirmPassword.isEmpty) {
      _showMessage('register_validation'.tr());
      return;
    }

    if (password != confirmPassword) {
      _showMessage('password_mismatch'.tr());
      return;
    }

    if (password.length < 6) {
      _showMessage('password_min_length'.tr());
      return;
    }

    // -------------------------------------
    // بدء التسجيل
    // -------------------------------------

    setState(() {
      _isLoading = true;
    });

    try {
      await AuthService.register(name: name, email: email, password: password);

      if (!mounted) return;

      _showMessage('register_success'.tr());

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => const _RegistrationSuccessScreen(),
        ),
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

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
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

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: _textDirection,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 25),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 15),

                // =========================
                // زر الرجوع
                // =========================
                Align(
                  alignment: AlignmentDirectional.topStart,
                  child: IconButton(
                    onPressed: _isLoading
                        ? null
                        : () {
                            Navigator.pop(context);
                          },
                    icon: Icon(
                      _isArabic
                          ? Icons.arrow_forward_rounded
                          : Icons.arrow_back_rounded,
                      color: AppColors.green,
                    ),
                  ),
                ),

                const SizedBox(height: 5),

                // =========================
                // الشعار
                // =========================
                Center(
                  child: Container(
                    width: 85,
                    height: 85,
                    decoration: BoxDecoration(
                      color: AppColors.green,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: const Icon(
                      Icons.location_on_rounded,
                      color: AppColors.gold,
                      size: 50,
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // =========================
                // العنوان
                // =========================
                Text(
                  'register_title'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: AppColors.green,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  'register_subtitle'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.textSecondary,
                  ),
                ),

                const SizedBox(height: 30),

                // =========================
                // الاسم
                // =========================
                _buildLabel('name'.tr()),

                const SizedBox(height: 8),

                TextField(
                  controller: _nameController,
                  enabled: !_isLoading,
                  textDirection: _textDirection,
                  decoration: _inputDecoration(
                    hint: 'name'.tr(),
                    icon: Icons.person_outline_rounded,
                  ),
                ),

                const SizedBox(height: 18),

                // =========================
                // البريد
                // =========================
                _buildLabel('email'.tr()),

                const SizedBox(height: 8),

                TextField(
                  controller: _emailController,
                  enabled: !_isLoading,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: ui.TextDirection.ltr,
                  decoration: _inputDecoration(
                    hint: 'email'.tr(),
                    icon: Icons.email_outlined,
                  ),
                ),

                const SizedBox(height: 18),

                // =========================
                // كلمة المرور
                // =========================
                _buildLabel('password'.tr()),

                const SizedBox(height: 8),

                TextField(
                  controller: _passwordController,
                  enabled: !_isLoading,
                  obscureText: _obscurePassword,
                  textDirection: ui.TextDirection.ltr,
                  decoration: _inputDecoration(
                    hint: 'password'.tr(),
                    icon: Icons.lock_outline_rounded,
                    suffixIcon: IconButton(
                      onPressed: _isLoading
                          ? null
                          : () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // =========================
                // تأكيد كلمة المرور
                // =========================
                _buildLabel('confirm_password'.tr()),

                const SizedBox(height: 8),

                TextField(
                  controller: _confirmPasswordController,
                  enabled: !_isLoading,
                  obscureText: _obscureConfirmPassword,
                  textDirection: ui.TextDirection.ltr,
                  decoration: _inputDecoration(
                    hint: 'confirm_password'.tr(),
                    icon: Icons.lock_reset_outlined,
                    suffixIcon: IconButton(
                      onPressed: _isLoading
                          ? null
                          : () {
                              setState(() {
                                _obscureConfirmPassword =
                                    !_obscureConfirmPassword;
                              });
                            },
                      icon: Icon(
                        _obscureConfirmPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                // =========================
                // إنشاء الحساب
                // =========================
                SizedBox(
                  height: 55,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _register,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.green,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.green.withValues(
                        alpha: 0.6,
                      ),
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
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : Text(
                            'create_account'.tr(),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 18),

                // =========================
                // الانتقال لتسجيل الدخول
                // =========================
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'already_have_account'.tr(),
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    TextButton(
                      onPressed: _isLoading
                          ? null
                          : () {
                              Navigator.pop(context);
                            },
                      child: Text(
                        'login'.tr(),
                        style: const TextStyle(
                          color: AppColors.green,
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

  Widget _buildLabel(String text) {
    return Text(
      text,
      textAlign: TextAlign.end,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.text,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.textMuted),
      prefixIcon: Icon(icon, color: AppColors.green),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: AppColors.green, width: 1.5),
      ),
    );
  }
}

// =========================================
// شاشة مؤقتة بعد نجاح التسجيل
// =========================================

class _RegistrationSuccessScreen extends StatelessWidget {
  const _RegistrationSuccessScreen();

  @override
  Widget build(BuildContext context) {
    final isArabic = context.locale.languageCode == 'ar';

    return Directionality(
      textDirection: isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  color: AppColors.green,
                  size: 80,
                ),

                const SizedBox(height: 20),

                Text(
                  'register_success'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppColors.green,
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  'account_ready'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.textSecondary,
                  ),
                ),

                const SizedBox(height: 30),

                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  child: Text('continue'.tr()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
