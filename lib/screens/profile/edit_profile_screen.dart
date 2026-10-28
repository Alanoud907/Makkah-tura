// ============================================================================
// الملف: edit_profile_screen.dart
// الوظيفة: تعديل بيانات الحساب وتغيير كلمة المرور للمستخدم أو الأدمن.
// المسؤوليات:
// - تعديل الاسم والبريد
// - تغيير كلمة المرور بعد التحقق من كلمة المرور الحالية
// - إرسال التعديل إلى Backend وتحديث UserSession
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../services/auth_service.dart';

class EditProfileScreen extends StatefulWidget {
  final String currentName;
  final String currentEmail;

  const EditProfileScreen({
    super.key,
    required this.currentName,
    required this.currentEmail,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController nameController;
  late final TextEditingController emailController;
  final currentPasswordController = TextEditingController();
  final newPasswordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  bool isSaving = false;
  bool obscureCurrentPassword = true;
  bool obscureNewPassword = true;
  bool obscureConfirmPassword = true;

  bool get isArabic => context.locale.languageCode == 'ar';
  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.currentName);
    emailController = TextEditingController(text: widget.currentEmail);
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    currentPasswordController.dispose();
    newPasswordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Directionality(
            textDirection: textDirection,
            child: Text(
              message,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
          ),
        ),
      );
  }

  Future<void> saveProfile() async {
    final name = nameController.text.trim();
    final email = emailController.text.trim();
    final currentPassword = currentPasswordController.text;
    final newPassword = newPasswordController.text;
    final confirmPassword = confirmPasswordController.text;
    final wantsPasswordChange =
        currentPassword.isNotEmpty ||
        newPassword.isNotEmpty ||
        confirmPassword.isNotEmpty;

    if (name.isEmpty || email.isEmpty) {
      _showMessage('profile_required_fields'.tr());
      return;
    }

    if (UserSession.userId == null || !UserSession.isLoggedIn) {
      _showMessage('user_not_found'.tr());
      return;
    }

    if (wantsPasswordChange) {
      if (currentPassword.isEmpty ||
          newPassword.isEmpty ||
          confirmPassword.isEmpty) {
        _showMessage('password_change_required_fields'.tr());
        return;
      }
      if (newPassword.length < 6) {
        _showMessage('password_min_length'.tr());
        return;
      }
      if (newPassword != confirmPassword) {
        _showMessage('password_mismatch'.tr());
        return;
      }
    }

    setState(() => isSaving = true);

    try {
      final result = await AuthService.updateUser(
        userId: UserSession.userId!,
        name: name,
        email: email,
        currentPassword: wantsPasswordChange ? currentPassword : null,
        newPassword: wantsPasswordChange ? newPassword : null,
      );

      final user = Map<String, dynamic>.from(result['user'] ?? {});
      final updatedName = user['name']?.toString() ?? name;
      final updatedEmail = user['email']?.toString() ?? email;
      final passwordChanged = result['password_changed'] == true;

      UserSession.updateUser(name: updatedName, email: updatedEmail);

      if (!mounted) return;
      Navigator.pop(context, <String, String>{
        'name': updatedName,
        'email': updatedEmail,
        'message_key': passwordChanged
            ? 'profile_and_password_updated'
            : 'profile_updated',
      });
    } catch (e) {
      if (!mounted) return;
      var message = e.toString();
      if (message.startsWith('Exception: ')) {
        message = message.replaceFirst('Exception: ', '');
      }
      if (message.startsWith('Update user error: Exception: ')) {
        message = message.replaceFirst('Update user error: Exception: ', '');
      }
      _showMessage(message);
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: Icon(
              isArabic
                  ? Icons.arrow_forward_ios_rounded
                  : Icons.arrow_back_ios_new_rounded,
              color: AppColors.green,
            ),
            onPressed: isSaving ? null : () => Navigator.pop(context),
          ),
          title: Text(
            'edit_profile'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: isArabic
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 85,
                        height: 85,
                        decoration: BoxDecoration(
                          color: AppColors.goldSoft,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.gold, width: 2),
                        ),
                        child: const Icon(
                          Icons.person_outline,
                          color: AppColors.green,
                          size: 45,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'edit_profile_data'.tr(),
                        textDirection: textDirection,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 25),
                _buildField(
                  controller: nameController,
                  label: 'name'.tr(),
                  icon: Icons.person_outline,
                  keyboardType: TextInputType.name,
                ),
                const SizedBox(height: 15),
                _buildField(
                  controller: emailController,
                  label: 'email'.tr(),
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  forceLtr: true,
                ),
                const SizedBox(height: 28),
                Text(
                  'change_password_optional'.tr(),
                  textDirection: textDirection,
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'change_password_hint'.tr(),
                  textDirection: textDirection,
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 15),
                _buildField(
                  controller: currentPasswordController,
                  label: 'current_password'.tr(),
                  icon: Icons.lock_outline_rounded,
                  keyboardType: TextInputType.visiblePassword,
                  obscureText: obscureCurrentPassword,
                  forceLtr: true,
                  onToggleObscure: () => setState(
                    () => obscureCurrentPassword = !obscureCurrentPassword,
                  ),
                ),
                const SizedBox(height: 15),
                _buildField(
                  controller: newPasswordController,
                  label: 'new_password'.tr(),
                  icon: Icons.password_rounded,
                  keyboardType: TextInputType.visiblePassword,
                  obscureText: obscureNewPassword,
                  forceLtr: true,
                  onToggleObscure: () =>
                      setState(() => obscureNewPassword = !obscureNewPassword),
                ),
                const SizedBox(height: 15),
                _buildField(
                  controller: confirmPasswordController,
                  label: 'confirm_new_password'.tr(),
                  icon: Icons.lock_reset_rounded,
                  keyboardType: TextInputType.visiblePassword,
                  obscureText: obscureConfirmPassword,
                  forceLtr: true,
                  onToggleObscure: () => setState(
                    () => obscureConfirmPassword = !obscureConfirmPassword,
                  ),
                ),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: isSaving ? null : saveProfile,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.green,
                      disabledBackgroundColor: AppColors.greenDisabled,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: isSaving
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'save_changes'.tr(),
                            textDirection: textDirection,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton(
                    onPressed: isSaving ? null : () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.green),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      'cancel'.tr(),
                      textDirection: textDirection,
                      style: const TextStyle(
                        color: AppColors.green,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required TextInputType keyboardType,
    bool forceLtr = false,
    bool obscureText = false,
    VoidCallback? onToggleObscure,
  }) {
    final fieldDirection = forceLtr ? ui.TextDirection.ltr : textDirection;
    final fieldAlignment = forceLtr
        ? TextAlign.left
        : (isArabic ? TextAlign.right : TextAlign.left);

    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      enableSuggestions: !obscureText,
      autocorrect: !obscureText,
      textDirection: fieldDirection,
      textAlign: fieldAlignment,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.textSecondary),
        prefixIcon: Icon(icon, color: AppColors.green),
        suffixIcon: onToggleObscure == null
            ? null
            : IconButton(
                onPressed: onToggleObscure,
                icon: Icon(
                  obscureText
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppColors.green,
                ),
              ),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.green, width: 1.5),
        ),
      ),
    );
  }
}
