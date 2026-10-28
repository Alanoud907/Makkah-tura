// ============================================================================
// الملف: profile_screen.dart
// الوظيفة: عرض حساب المستخدم والإعدادات والانتقال للمفضلة والتحرير.
// الأقسام/المسؤوليات الرئيسية:
// - بيانات UserSession
// - تعديل الملف
// - المفضلة
// - تغيير اللغة/تسجيل الخروج
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

import 'edit_profile_screen.dart';
import '../favorites/favorites_screen.dart';
import '../admin/admin_dashboard_screen.dart';
import 'my_ratings_screen.dart';
import '../auth/login_screen.dart';
import '../../services/auth_service.dart';

class ProfileScreen extends StatefulWidget {
  final bool showBackButton;

  const ProfileScreen({super.key, this.showBackButton = true});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String userName = '';
  String userEmail = '';
  bool notificationsEnabled = true;

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  String get currentLanguageName {
    return isArabic ? 'language_arabic'.tr() : 'language_english'.tr();
  }

  @override
  void initState() {
    super.initState();

    userName = UserSession.userName;
    userEmail = UserSession.userEmail;
  }

  Future<void> openEditProfile() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            EditProfileScreen(currentName: userName, currentEmail: userEmail),
      ),
    );

    if (result != null && result is Map<String, String>) {
      final updatedName = result['name'] ?? userName;
      final updatedEmail = result['email'] ?? userEmail;
      final messageKey = result['message_key'];

      setState(() {
        userName = updatedName;
        userEmail = updatedEmail;
      });

      UserSession.updateUser(name: updatedName, email: updatedEmail);

      if (messageKey != null && messageKey.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Directionality(
                textDirection: textDirection,
                child: Text(
                  messageKey.tr(),
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                ),
              ),
            ),
          );
      }
    }
  }

  void showLanguageDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Directionality(
          textDirection: textDirection,
          child: AlertDialog(
            title: Text(
              'language'.tr(),
              textDirection: textDirection,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
              style: const TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.bold,
              ),
            ),
            contentPadding: const EdgeInsets.fromLTRB(20, 15, 20, 10),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildLanguageOption(
                  dialogContext: dialogContext,
                  locale: const Locale('ar'),
                  title: 'language_arabic'.tr(),
                  icon: Icons.language_rounded,
                ),
                const SizedBox(height: 10),
                _buildLanguageOption(
                  dialogContext: dialogContext,
                  locale: const Locale('en'),
                  title: 'language_english'.tr(),
                  icon: Icons.language_rounded,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildLanguageOption({
    required BuildContext dialogContext,
    required Locale locale,
    required String title,
    required IconData icon,
  }) {
    final isSelected = context.locale.languageCode == locale.languageCode;

    return InkWell(
      onTap: () async {
        Navigator.pop(dialogContext);

        await context.setLocale(locale);

        if (mounted) {
          setState(() {});
        }
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.greenSoft : AppColors.background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.green : AppColors.border,
          ),
        ),
        child: Row(
          textDirection: textDirection,
          children: [
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isSelected ? AppColors.green : AppColors.textMuted,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                textDirection: textDirection,
                textAlign: isArabic ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Icon(icon, color: AppColors.green, size: 24),
          ],
        ),
      ),
    );
  }

  void showLogoutDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Directionality(
          textDirection: textDirection,
          child: AlertDialog(
            title: Text(
              'logout'.tr(),
              textDirection: textDirection,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
            content: Text(
              'logout_confirmation'.tr(),
              textDirection: textDirection,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
            actionsAlignment: isArabic
                ? MainAxisAlignment.start
                : MainAxisAlignment.end,
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: Text(
                  'cancel'.tr(),
                  textDirection: textDirection,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(dialogContext);

                  UserSession.clear();

                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const LoginScreen(),
                    ),
                    (route) => false,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: Colors.white,
                ),
                child: Text('logout'.tr(), textDirection: textDirection),
              ),
            ],
          ),
        );
      },
    );
  }

  void showAboutDialogBox() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Directionality(
          textDirection: textDirection,
          child: AlertDialog(
            title: Text(
              'about_app'.tr(),
              textDirection: textDirection,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
            content: Text(
              'about_app_description'.tr(),
              textDirection: textDirection,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: Text(
                  'ok'.tr(),
                  textDirection: textDirection,
                  style: const TextStyle(color: AppColors.green),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void showHelpDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Directionality(
          textDirection: textDirection,
          child: AlertDialog(
            title: Text(
              'help'.tr(),
              textDirection: textDirection,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
            content: Text(
              'help_description'.tr(),
              textDirection: textDirection,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: Text(
                  'ok'.tr(),
                  textDirection: textDirection,
                  style: const TextStyle(color: AppColors.green),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void openFavorites() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const FavoritesScreen()),
    );
  }

  void openMyRatings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const MyRatingsScreen()),
    );
  }

  void openAdminDashboard() {
    if (!UserSession.isAdmin) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AdminDashboardScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayName = userName.isEmpty ? 'default_user_name'.tr() : userName;

    final displayEmail = userEmail.isEmpty ? 'no_email'.tr() : userEmail;

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: AppColors.background,

        appBar: AppBar(
          automaticallyImplyLeading: widget.showBackButton,
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,
          title: Text(
            'my_account'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 85,
                        height: 85,
                        decoration: const BoxDecoration(
                          color: AppColors.goldSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_outline_rounded,
                          color: AppColors.green,
                          size: 48,
                        ),
                      ),

                      const SizedBox(height: 15),

                      Text(
                        displayName,
                        textDirection: textDirection,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Text(
                        displayEmail,
                        textDirection: ui.TextDirection.ltr,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 12),

                      const SizedBox(height: 18),

                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: openEditProfile,
                          icon: const Icon(Icons.edit_outlined, size: 19),
                          label: Text(
                            'edit_profile'.tr(),
                            textDirection: textDirection,
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.green,
                            side: const BorderSide(color: AppColors.green),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                _buildSectionTitle('account_information'.tr()),

                const SizedBox(height: 10),

                _buildInfoCard(
                  icon: Icons.person_outline_rounded,
                  title: 'name'.tr(),
                  value: displayName,
                ),

                const SizedBox(height: 10),

                _buildInfoCard(
                  icon: Icons.email_outlined,
                  title: 'email'.tr(),
                  value: displayEmail,
                  forceLtr: true,
                ),

                const SizedBox(height: 10),

                const SizedBox(height: 25),

                _buildSectionTitle('settings'.tr()),

                const SizedBox(height: 10),

                // الإشعارات
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    textDirection: textDirection,
                    children: [
                      Switch(
                        value: notificationsEnabled,
                        activeThumbColor: AppColors.green,
                        onChanged: (value) {
                          setState(() {
                            notificationsEnabled = value;
                          });
                        },
                      ),

                      const SizedBox(width: 8),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: isArabic
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            Text(
                              'notifications'.tr(),
                              textDirection: textDirection,
                              textAlign: isArabic
                                  ? TextAlign.right
                                  : TextAlign.left,
                              style: const TextStyle(
                                color: AppColors.text,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            const SizedBox(height: 3),

                            Text(
                              'notifications_description'.tr(),
                              textDirection: textDirection,
                              textAlign: isArabic
                                  ? TextAlign.right
                                  : TextAlign.left,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 12),

                      _buildIconBox(Icons.notifications_none_rounded),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // اللغة
                _buildActionCard(
                  icon: Icons.language_rounded,
                  title: 'language'.tr(),
                  subtitle: currentLanguageName,
                  onTap: showLanguageDialog,
                ),

                const SizedBox(height: 10),

                _buildActionCard(
                  icon: Icons.favorite_border_rounded,
                  title: 'favorites'.tr(),
                  subtitle: 'favorites_description'.tr(),
                  onTap: openFavorites,
                ),

                const SizedBox(height: 10),

                _buildActionCard(
                  icon: Icons.star_outline_rounded,
                  title: 'my_ratings'.tr(),
                  subtitle: 'my_ratings_description'.tr(),
                  onTap: openMyRatings,
                ),

                if (UserSession.isAdmin) ...[
                  const SizedBox(height: 10),
                  _buildActionCard(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'admin_dashboard'.tr(),
                    subtitle: 'admin_dashboard_description'.tr(),
                    onTap: openAdminDashboard,
                  ),
                ],

                const SizedBox(height: 10),

                _buildActionCard(
                  icon: Icons.info_outline_rounded,
                  title: 'about_app'.tr(),
                  subtitle: 'about_app_short'.tr(),
                  onTap: showAboutDialogBox,
                ),

                const SizedBox(height: 10),

                _buildActionCard(
                  icon: Icons.help_outline_rounded,
                  title: 'help'.tr(),
                  subtitle: 'help_short'.tr(),
                  onTap: showHelpDialog,
                ),

                const SizedBox(height: 25),

                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: showLogoutDialog,
                    icon: const Icon(Icons.logout_rounded),
                    label: Text('logout'.tr(), textDirection: textDirection),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 25),

                Text(
                  'app_name'.tr(),
                  textDirection: textDirection,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  'app_footer_short'.tr(),
                  textDirection: textDirection,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                  ),
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Align(
      alignment: isArabic ? Alignment.centerRight : Alignment.centerLeft,
      child: Text(
        title,
        textDirection: textDirection,
        style: const TextStyle(
          color: AppColors.green,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildIconBox(IconData icon) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: AppColors.goldSoft,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Icon(icon, color: AppColors.green, size: 27),
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String title,
    required String value,
    bool forceLtr = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        textDirection: textDirection,
        children: [
          _buildIconBox(icon),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: isArabic
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  textDirection: textDirection,
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  value,
                  textDirection: forceLtr
                      ? ui.TextDirection.ltr
                      : textDirection,
                  textAlign: forceLtr
                      ? TextAlign.left
                      : (isArabic ? TextAlign.right : TextAlign.left),
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          textDirection: textDirection,
          children: [
            Icon(
              isArabic
                  ? Icons.arrow_back_ios_rounded
                  : Icons.arrow_forward_ios_rounded,
              color: AppColors.green,
              size: 16,
            ),

            const SizedBox(width: 10),

            Expanded(
              child: Column(
                crossAxisAlignment: isArabic
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    textDirection: textDirection,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    subtitle,
                    textDirection: textDirection,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 12),

            _buildIconBox(icon),
          ],
        ),
      ),
    );
  }
}
