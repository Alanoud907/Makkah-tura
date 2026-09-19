import 'package:flutter/material.dart';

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
      _showMessage('فضلاً أكمل جميع البيانات');
      return;
    }

    if (password != confirmPassword) {
      _showMessage('كلمتا المرور غير متطابقتين');
      return;
    }

    if (password.length < 6) {
      _showMessage('كلمة المرور يجب أن تكون 6 أحرف على الأقل');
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

      _showMessage('تم إنشاء الحساب بنجاح');

      // الانتقال لاختيار نوع المستخدم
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
      SnackBar(content: Text(message, textDirection: TextDirection.rtl)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F2),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 15),

              // زر الرجوع
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  onPressed: _isLoading
                      ? null
                      : () {
                          Navigator.pop(context);
                        },
                  icon: const Icon(
                    Icons.arrow_forward_rounded,
                    color: Color(0xFF287D5A),
                  ),
                ),
              ),

              const SizedBox(height: 5),

              // الشعار
              Center(
                child: Container(
                  width: 85,
                  height: 85,
                  decoration: BoxDecoration(
                    color: const Color(0xFF287D5A),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: const Icon(
                    Icons.location_on_rounded,
                    color: Color(0xFFD8B45A),
                    size: 50,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                'إنشاء حساب',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF287D5A),
                ),
              ),

              const SizedBox(height: 8),

              const Text(
                'أنشئ حسابك وابدأ باكتشاف مكة',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: Color(0xFF777777)),
              ),

              const SizedBox(height: 30),

              // الاسم
              _buildLabel('الاسم'),

              const SizedBox(height: 8),

              TextField(
                controller: _nameController,
                enabled: !_isLoading,
                textDirection: TextDirection.rtl,
                decoration: _inputDecoration(
                  hint: 'أدخل اسمك',
                  icon: Icons.person_outline_rounded,
                ),
              ),

              const SizedBox(height: 18),

              // البريد
              _buildLabel('البريد الإلكتروني'),

              const SizedBox(height: 8),

              TextField(
                controller: _emailController,
                enabled: !_isLoading,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: _inputDecoration(
                  hint: 'example@email.com',
                  icon: Icons.email_outlined,
                ),
              ),

              const SizedBox(height: 18),

              // كلمة المرور
              _buildLabel('كلمة المرور'),

              const SizedBox(height: 8),

              TextField(
                controller: _passwordController,
                enabled: !_isLoading,
                obscureText: _obscurePassword,
                textDirection: TextDirection.ltr,
                decoration: _inputDecoration(
                  hint: 'أدخل كلمة المرور',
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
                      color: const Color(0xFF777777),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 18),

              // تأكيد كلمة المرور
              _buildLabel('تأكيد كلمة المرور'),

              const SizedBox(height: 8),

              TextField(
                controller: _confirmPasswordController,
                enabled: !_isLoading,
                obscureText: _obscureConfirmPassword,
                textDirection: TextDirection.ltr,
                decoration: _inputDecoration(
                  hint: 'أعد إدخال كلمة المرور',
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
                      color: const Color(0xFF777777),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // إنشاء الحساب
              SizedBox(
                height: 55,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _register,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF287D5A),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFF287D5A)
                        .withValues(alpha: 0.6),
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
                      : const Text(
                          'إنشاء الحساب',
                          textDirection: TextDirection.rtl,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 18),

              // الانتقال لتسجيل الدخول
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'لديك حساب بالفعل؟',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(color: Color(0xFF666666)),
                  ),
                  TextButton(
                    onPressed: _isLoading
                        ? null
                        : () {
                            Navigator.pop(context);
                          },
                    child: const Text(
                      'تسجيل الدخول',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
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
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: Color(0xFF333333),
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
      hintStyle: const TextStyle(color: Color(0xFFAAAAAA)),
      prefixIcon: Icon(icon, color: const Color(0xFF287D5A)),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFF287D5A), width: 1.5),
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
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F2),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.check_circle_outline_rounded,
                color: Color(0xFF287D5A),
                size: 80,
              ),
              const SizedBox(height: 20),
              const Text(
                'تم إنشاء الحساب بنجاح',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF287D5A),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'يمكنك الآن اختيار نوع الزيارة',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: Color(0xFF777777)),
              ),
              const SizedBox(height: 30),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: const Text('متابعة', textDirection: TextDirection.rtl),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
