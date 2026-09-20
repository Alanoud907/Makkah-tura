import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'edit_profile_screen.dart';
import '../favorites/favorites_screen.dart';
import '../auth/login_screen.dart';
import '../../services/user_session.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String userName = '';
  String userEmail = '';
  String userType = 'غير محدد';

  bool notificationsEnabled = true;

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  String translatedUserType(String type) {
    switch (type) {
      case 'معتمر':
        return 'visitor_umrah'.tr();

      case 'حاج':
        return 'visitor_hajj'.tr();

      case 'زائر / سائح':
        return 'visitor_tourist'.tr();

      case 'غير محدد':
        return 'user_type_not_specified'.tr();

      default:
        return type;
    }
  }

  String get currentLanguageName {
    return isArabic ? 'language_arabic'.tr() : 'language_english'.tr();
  }

  @override
  void initState() {
    super.initState();

    userName = UserSession.userName;
    userEmail = UserSession.userEmail;
    userType = UserSession.userType;
  }

  Future<void> openEditProfile() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => EditProfileScreen(
          currentName: userName,
          currentEmail: userEmail,
          currentUserType: userType,
        ),
      ),
    );

    if (result != null && result is Map<String, String>) {
      final updatedName = result['name'] ?? userName;
      final updatedEmail = result['email'] ?? userEmail;
      final updatedUserType = result['userType'] ?? userType;

      setState(() {
        userName = updatedName;
        userEmail = updatedEmail;
        userType = updatedUserType;
      });

      UserSession.updateUser(
        name: updatedName,
        email: updatedEmail,
        userType: updatedUserType,
      );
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
                color: Color(0xFF287D5A),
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
          color: isSelected ? const Color(0xFFE8F3EE) : const Color(0xFFF8F7F2),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF287D5A)
                : const Color(0xFFE5E0D6),
          ),
        ),
        child: Row(
          textDirection: textDirection,
          children: [
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isSelected
                  ? const Color(0xFF287D5A)
                  : const Color(0xFFAAAAAA),
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                textDirection: textDirection,
                textAlign: isArabic ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                  color: Color(0xFF333333),
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Icon(icon, color: const Color(0xFF287D5A), size: 24),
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
                  style: const TextStyle(color: Color(0xFF777777)),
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
                  backgroundColor: const Color(0xFF287D5A),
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
                  style: const TextStyle(color: Color(0xFF287D5A)),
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
                  style: const TextStyle(color: Color(0xFF287D5A)),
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

  @override
  Widget build(BuildContext context) {
    final displayName = userName.isEmpty ? 'default_user_name'.tr() : userName;

    final displayEmail = userEmail.isEmpty ? 'no_email'.tr() : userEmail;

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F7F2),

        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F7F2),
          elevation: 0,
          centerTitle: true,
          title: Text(
            'my_account'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: Color(0xFF287D5A),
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
                          color: Color(0xFFF7F0DC),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_outline_rounded,
                          color: Color(0xFF287D5A),
                          size: 48,
                        ),
                      ),

                      const SizedBox(height: 15),

                      Text(
                        displayName,
                        textDirection: textDirection,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF333333),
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
                          color: Color(0xFF888888),
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 12),

                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F3EE),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          translatedUserType(userType),
                          textDirection: textDirection,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF287D5A),
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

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
                            foregroundColor: const Color(0xFF287D5A),
                            side: const BorderSide(color: Color(0xFF287D5A)),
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

                _buildInfoCard(
                  icon: Icons.location_on_outlined,
                  title: 'visit_type'.tr(),
                  value: translatedUserType(userType),
                ),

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
                        activeThumbColor: const Color(0xFF287D5A),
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
                                color: Color(0xFF333333),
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
                                color: Color(0xFF888888),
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
                    color: Color(0xFF287D5A),
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  'app_footer_short'.tr(),
                  textDirection: textDirection,
                  style: const TextStyle(
                    color: Color(0xFF999999),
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
          color: Color(0xFF287D5A),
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
        color: const Color(0xFFF7F0DC),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Icon(icon, color: const Color(0xFF287D5A), size: 27),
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
                    color: Color(0xFF888888),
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
                    color: Color(0xFF333333),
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
              color: const Color(0xFF287D5A),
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
                      color: Color(0xFF333333),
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
                      color: Color(0xFF888888),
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
