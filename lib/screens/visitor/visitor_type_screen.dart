import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/user_session.dart';

import '../home/home_screen.dart';

class VisitorTypeScreen extends StatefulWidget {
  const VisitorTypeScreen({super.key});

  @override
  State<VisitorTypeScreen> createState() => _VisitorTypeScreenState();
}

class _VisitorTypeScreenState extends State<VisitorTypeScreen> {
  String? selectedType;

  bool isSaving = false;

  final Color green = const Color(0xFF287D5A);
  final Color gold = const Color(0xFFD8B45A);
  final Color background = const Color(0xFFF8F7F2);

  void selectType(String type) {
    setState(() {
      selectedType = type;
    });
  }

  Future<void> continueToHome() async {
    if (selectedType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'فضلاً اختر نوع الزيارة أولاً',
            textDirection: TextDirection.rtl,
          ),
        ),
      );

      return;
    }

    if (UserSession.userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذر تحديد المستخدم الحالي',
            textDirection: TextDirection.rtl,
          ),
        ),
      );

      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      final result = await AuthService.updateUser(
        userId: UserSession.userId!,
        userType: selectedType!,
      );

      final user = Map<String, dynamic>.from(result['user'] ?? {});

      UserSession.updateUser(
        userType: user['user_type']?.toString() ?? selectedType!,
      );

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => HomeScreen(visitorType: selectedType!),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      String message = e.toString();

      if (message.startsWith('Exception: ')) {
        message = message.replaceFirst('Exception: ', '');
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message, textDirection: TextDirection.rtl)),
      );
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            children: [
              const SizedBox(height: 20),

              Text(
                'مكة تُرى',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  color: green,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 12),

              Text(
                'كيف ترغب باستكشاف مكة؟',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: green,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 8),

              const Text(
                'اختر نوع زيارتك لتجربة أفضل',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF777777), fontSize: 15),
              ),

              const SizedBox(height: 28),

              _buildVisitorCard(
                type: 'معتمر',
                description: 'أستكشف مكة للعمرة',
                icon: Icons.mosque_outlined,
              ),

              const SizedBox(height: 14),

              _buildVisitorCard(
                type: 'حاج',
                description: 'أستكشف مكة للحج',
                icon: Icons.mosque,
              ),

              const SizedBox(height: 14),

              _buildVisitorCard(
                type: 'زائر / سائح',
                description: 'أستكشف معالم مكة',
                icon: Icons.location_on_outlined,
              ),

              const Spacer(),

              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: isSaving ? null : continueToHome,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: green,
                    disabledBackgroundColor: const Color(0xFF9BC4B2),
                    foregroundColor: Colors.white,
                    elevation: 0,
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
                      : const Text(
                          'متابعة',
                          textDirection: TextDirection.rtl,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 25),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVisitorCard({
    required String type,
    required String description,
    required IconData icon,
  }) {
    final bool isSelected = selectedType == type;

    return GestureDetector(
      onTap: isSaving ? null : () => selectType(type),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? green : Colors.transparent,
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          textDirection: TextDirection.rtl,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: isSelected ? green : gold.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: isSelected ? gold : green, size: 30),
            ),

            const SizedBox(width: 16),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    type,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      color: green,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    description,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      color: Color(0xFF777777),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 10),

            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? green : const Color(0xFFCCCCCC),
                  width: 2,
                ),
                color: isSelected ? green : Colors.transparent,
              ),
              child: isSelected
                  ? const Icon(Icons.check, color: Colors.white, size: 15)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
