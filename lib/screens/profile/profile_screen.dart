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

  @override
  void initState() {
    super.initState();

    // تحميل بيانات المستخدم الحالي
    userName = UserSession.userName;
    userEmail = UserSession.userEmail;
    userType = UserSession.userType;
  }

  // تعديل الملف الشخصي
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

      // تحديث بيانات المستخدم الحالية داخل الجلسة
      UserSession.updateUser(
        name: updatedName,
        email: updatedEmail,
        userType: updatedUserType,
      );
    }
  }

  // تسجيل الخروج
  void showLogoutDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('تسجيل الخروج', textDirection: TextDirection.rtl),
          content: const Text(
            'هل أنت متأكد من رغبتك في تسجيل الخروج؟',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.right,
          ),
          actionsAlignment: MainAxisAlignment.start,
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text(
                'إلغاء',
                style: TextStyle(color: Color(0xFF777777)),
              ),
            ),

            ElevatedButton(
              onPressed: () {
                // إغلاق نافذة التأكيد
                Navigator.pop(dialogContext);

                // مسح بيانات الجلسة الحالية
                UserSession.clear();

                // العودة إلى شاشة تسجيل الدخول
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginScreen()),
                  (route) => false,
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF287D5A),
                foregroundColor: Colors.white,
              ),
              child: const Text(
                'تسجيل الخروج',
                textDirection: TextDirection.rtl,
              ),
            ),
          ],
        );
      },
    );
  }

  // عن التطبيق
  void showAboutDialogBox() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('عن مكة تُرى', textDirection: TextDirection.rtl),
          content: const Text(
            'مكة تُرى هو تطبيق يساعد الزائر على استكشاف معالم مكة المكرمة والتعرف عليها بطريقة تفاعلية باستخدام الخريطة وتقنية التعرف على الصور.',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.right,
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text(
                'حسنًا',
                style: TextStyle(color: Color(0xFF287D5A)),
              ),
            ),
          ],
        );
      },
    );
  }

  // المساعدة
  void showHelpDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('المساعدة', textDirection: TextDirection.rtl),
          content: const Text(
            'يمكنك استخدام الخريطة لاستكشاف المعالم، أو استخدام ميزة صوّر واكتشف للتعرف على المعلم من خلال الصورة.',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.right,
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text(
                'حسنًا',
                style: TextStyle(color: Color(0xFF287D5A)),
              ),
            ),
          ],
        );
      },
    );
  }

  // المفضلة
  void openFavorites() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const FavoritesScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F2),

      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F7F2),
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'حسابي',
          textDirection: TextDirection.rtl,
          style: TextStyle(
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
              // صورة وبيانات المستخدم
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
                      userName.isEmpty ? 'مستخدم مكة تُرى' : userName,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF333333),
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 5),

                    Text(
                      userEmail.isEmpty ? 'لا يوجد بريد إلكتروني' : userEmail,
                      textDirection: TextDirection.ltr,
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
                        userType,
                        textDirection: TextDirection.rtl,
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
                        label: const Text(
                          'تعديل الملف الشخصي',
                          textDirection: TextDirection.rtl,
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

              // معلومات الحساب
              _buildSectionTitle('معلومات الحساب'),

              const SizedBox(height: 10),

              _buildInfoCard(
                icon: Icons.person_outline_rounded,
                title: 'الاسم',
                value: userName.isEmpty ? 'مستخدم مكة تُرى' : userName,
              ),

              const SizedBox(height: 10),

              _buildInfoCard(
                icon: Icons.email_outlined,
                title: 'البريد الإلكتروني',
                value: userEmail.isEmpty ? 'لا يوجد بريد إلكتروني' : userEmail,
              ),

              const SizedBox(height: 10),

              _buildInfoCard(
                icon: Icons.location_on_outlined,
                title: 'نوع الزيارة',
                value: userType,
              ),

              const SizedBox(height: 25),

              // الإعدادات
              _buildSectionTitle('الإعدادات'),

              const SizedBox(height: 10),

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

                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'الإشعارات',
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              color: Color(0xFF333333),
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'السماح باستقبال الإشعارات',
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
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

              _buildActionCard(
                icon: Icons.favorite_border_rounded,
                title: 'المفضلة',
                subtitle: 'الأماكن التي أضفتها إلى المفضلة',
                onTap: openFavorites,
              ),

              const SizedBox(height: 10),

              _buildActionCard(
                icon: Icons.info_outline_rounded,
                title: 'عن مكة تُرى',
                subtitle: 'تعرف أكثر على التطبيق',
                onTap: showAboutDialogBox,
              ),

              const SizedBox(height: 10),

              _buildActionCard(
                icon: Icons.help_outline_rounded,
                title: 'المساعدة',
                subtitle: 'تعرف على طريقة استخدام التطبيق',
                onTap: showHelpDialog,
              ),

              const SizedBox(height: 25),

              // تسجيل الخروج
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: showLogoutDialog,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text(
                    'تسجيل الخروج',
                    textDirection: TextDirection.rtl,
                  ),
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

              const Text(
                'مكة تُرى',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  color: Color(0xFF287D5A),
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 5),

              const Text(
                'استكشف مكة بطريقة مختلفة',
                textDirection: TextDirection.rtl,
                style: TextStyle(color: Color(0xFF999999), fontSize: 12),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Align(
      alignment: Alignment.centerRight,
      child: Text(
        title,
        textDirection: TextDirection.rtl,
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
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          _buildIconBox(icon),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  title,
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(
                    color: Color(0xFF888888),
                    fontSize: 12,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  value,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.right,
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
          children: [
            const Icon(
              Icons.arrow_back_ios_rounded,
              color: Color(0xFF287D5A),
              size: 16,
            ),

            const SizedBox(width: 10),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    title,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      color: Color(0xFF333333),
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    subtitle,
                    textDirection: TextDirection.rtl,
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
