import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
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

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  void selectType(String type) {
    setState(() {
      selectedType = type;
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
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

  Future<void> continueToHome() async {
    if (selectedType == null) {
      _showMessage('visitor_type_required'.tr());
      return;
    }

    if (UserSession.userId == null) {
      _showMessage('user_not_found'.tr());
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

      _showMessage(message);
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  String _typeTitle(String type) {
    switch (type) {
      case 'معتمر':
        return 'visitor_umrah'.tr();

      case 'حاج':
        return 'visitor_hajj'.tr();

      case 'زائر / سائح':
        return 'visitor_tourist'.tr();

      default:
        return type;
    }
  }

  String _typeDescription(String type) {
    switch (type) {
      case 'معتمر':
        return 'visitor_umrah_description'.tr();

      case 'حاج':
        return 'visitor_hajj_description'.tr();

      case 'زائر / سائح':
        return 'visitor_tourist_description'.tr();

      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(
              children: [
                const SizedBox(height: 20),

                Text(
                  'app_name'.tr(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: green,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  'visitor_type_title'.tr(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: green,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  'visitor_type_subtitle'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF777777),
                    fontSize: 15,
                  ),
                ),

                const SizedBox(height: 28),

                _buildVisitorCard(type: 'معتمر', icon: Icons.mosque_outlined),

                const SizedBox(height: 14),

                _buildVisitorCard(type: 'حاج', icon: Icons.mosque),

                const SizedBox(height: 14),

                _buildVisitorCard(
                  type: 'زائر / سائح',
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
                        : Text(
                            'continue'.tr(),
                            style: const TextStyle(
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
      ),
    );
  }

  Widget _buildVisitorCard({required String type, required IconData icon}) {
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
          textDirection: textDirection,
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
                crossAxisAlignment: isArabic
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Text(
                    _typeTitle(type),
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    style: TextStyle(
                      color: green,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    _typeDescription(type),
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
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
