import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/user_session.dart';

class EditProfileScreen extends StatefulWidget {
  final String currentName;
  final String currentEmail;
  final String currentUserType;

  const EditProfileScreen({
    super.key,
    required this.currentName,
    required this.currentEmail,
    required this.currentUserType,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController nameController;
  late final TextEditingController emailController;

  late String selectedUserType;

  bool isSaving = false;

  final List<String> userTypes = ['معتمر', 'حاج', 'زائر / سائح'];

  @override
  void initState() {
    super.initState();

    nameController = TextEditingController(text: widget.currentName);

    emailController = TextEditingController(text: widget.currentEmail);

    selectedUserType = widget.currentUserType;

    if (!userTypes.contains(selectedUserType)) {
      selectedUserType = 'زائر / سائح';
    }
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
        const SnackBar(
          content: Text(
            'يرجى تعبئة جميع البيانات.',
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
            'تعذر تحديد المستخدم الحالي.',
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
        name: name,
        email: email,
        userType: selectedUserType,
      );

      final user = Map<String, dynamic>.from(result['user'] ?? {});

      UserSession.updateUser(
        name: user['name']?.toString() ?? name,
        email: user['email']?.toString() ?? email,
        userType: user['user_type']?.toString() ?? selectedUserType,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم حفظ التعديلات بنجاح',
            textDirection: TextDirection.rtl,
          ),
        ),
      );

      Navigator.pop(context, {
        'name': user['name']?.toString() ?? name,
        'email': user['email']?.toString() ?? email,
        'userType': user['user_type']?.toString() ?? selectedUserType,
      });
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
      backgroundColor: const Color(0xFFF8F7F2),

      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F7F2),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF287D5A)),
          onPressed: isSaving
              ? null
              : () {
                  Navigator.pop(context);
                },
        ),
        title: const Text(
          'تعديل الملف الشخصي',
          textDirection: TextDirection.rtl,
          style: TextStyle(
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

                    const Text(
                      'تعديل بياناتك',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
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
                label: 'الاسم',
                icon: Icons.person_outline,
                keyboardType: TextInputType.name,
              ),

              const SizedBox(height: 15),

              _buildField(
                controller: emailController,
                label: 'البريد الإلكتروني',
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
              ),

              const SizedBox(height: 15),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE0E0E0)),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selectedUserType,
                    isExpanded: true,
                    alignment: Alignment.centerRight,
                    icon: const Icon(
                      Icons.keyboard_arrow_down,
                      color: Color(0xFF287D5A),
                    ),
                    items: userTypes.map((type) {
                      return DropdownMenuItem<String>(
                        value: type,
                        child: Text(
                          type,
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(
                            color: Color(0xFF333333),
                            fontSize: 15,
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: isSaving
                        ? null
                        : (value) {
                            if (value == null) {
                              return;
                            }

                            setState(() {
                              selectedUserType = value;
                            });
                          },
                  ),
                ),
              ),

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
                      : const Text(
                          'حفظ التعديلات',
                          textDirection: TextDirection.rtl,
                          style: TextStyle(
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
                  child: const Text(
                    'إلغاء',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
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
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required TextInputType keyboardType,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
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
