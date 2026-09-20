import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/user_session.dart';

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

  bool isSaving = false;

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
    super.dispose();
  }

  Future<void> saveProfile() async {
    final name = nameController.text.trim();
    final email = emailController.text.trim();

    if (name.isEmpty || email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Directionality(
            textDirection: textDirection,
            child: Text(
              'profile_required_fields'.tr(),
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
          ),
        ),
      );

      return;
    }

    if (UserSession.userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Directionality(
            textDirection: textDirection,
            child: Text(
              'user_not_found'.tr(),
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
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
        name: name,
        email: email,
      );

      final user = Map<String, dynamic>.from(result['user'] ?? {});

      UserSession.updateUser(
        name: user['name']?.toString() ?? name,
        email: user['email']?.toString() ?? email,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Directionality(
            textDirection: textDirection,
            child: Text(
              'profile_updated'.tr(),
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
            ),
          ),
        ),
      );

      Navigator.pop(context, {
        'name': user['name']?.toString() ?? name,
        'email': user['email']?.toString() ?? email,
      });
    } catch (e) {
      if (!mounted) return;

      String message = e.toString();

      if (message.startsWith('Exception: ')) {
        message = message.replaceFirst('Exception: ', '');
      }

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
    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F7F2),

        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F7F2),
          elevation: 0,
          centerTitle: true,

          leading: IconButton(
            icon: Icon(
              isArabic ? Icons.arrow_back_ios_new : Icons.arrow_forward_ios,
              color: const Color(0xFF287D5A),
            ),
            onPressed: isSaving
                ? null
                : () {
                    Navigator.pop(context);
                  },
          ),

          title: Text(
            'edit_profile'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: Color(0xFF287D5A),
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),

        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),

            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),

                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                  ),

                  child: Column(
                    children: [
                      Container(
                        width: 85,
                        height: 85,

                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F0DC),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFD8B45A),
                            width: 2,
                          ),
                        ),

                        child: const Icon(
                          Icons.person_outline,
                          color: Color(0xFF287D5A),
                          size: 45,
                        ),
                      ),

                      const SizedBox(height: 12),

                      Text(
                        'edit_profile_data'.tr(),
                        textDirection: textDirection,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF333333),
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

                const SizedBox(height: 15),

                const SizedBox(height: 30),

                SizedBox(
                  width: double.infinity,
                  height: 55,

                  child: ElevatedButton(
                    onPressed: isSaving ? null : saveProfile,

                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF287D5A),
                      disabledBackgroundColor: const Color(0xFF9BC4B2),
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
                    onPressed: isSaving
                        ? null
                        : () {
                            Navigator.pop(context);
                          },

                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFF287D5A)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),

                    child: Text(
                      'cancel'.tr(),
                      textDirection: textDirection,
                      style: const TextStyle(
                        color: Color(0xFF287D5A),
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
  }) {
    final fieldDirection = forceLtr ? ui.TextDirection.ltr : textDirection;

    final fieldAlignment = forceLtr
        ? TextAlign.left
        : (isArabic ? TextAlign.right : TextAlign.left);

    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textDirection: fieldDirection,
      textAlign: fieldAlignment,

      decoration: InputDecoration(
        labelText: label,

        labelStyle: const TextStyle(color: Color(0xFF777777)),

        prefixIcon: Icon(icon, color: const Color(0xFF287D5A)),

        filled: true,
        fillColor: Colors.white,

        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),

        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),

        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF287D5A), width: 1.5),
        ),
      ),
    );
  }
}
