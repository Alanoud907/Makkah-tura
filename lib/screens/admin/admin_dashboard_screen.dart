// ============================================================================
// الملف: admin_dashboard_screen.dart
// الوظيفة: لوحة إدارة خاصة بالمستخدم الذي role=admin فقط.
// الأقسام:
// - نظرة عامة وإحصاءات
// - إدارة المعالم (إضافة/تعديل/حذف)
// - إدارة المستخدمين والصلاحيات
// - إدارة التقييمات وحذف التقييم غير المناسب
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../services/admin_service.dart';
import '../../services/auth_service.dart';
import 'admin_content_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  bool isLoading = true;
  String? errorMessage;
  Map<String, dynamic> dashboard = {};
  List<Map<String, dynamic>> users = [];
  List<Map<String, dynamic>> places = [];
  List<Map<String, dynamic>> reviews = [];

  bool get isArabic => context.locale.languageCode == 'ar';
  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  @override
  void initState() {
    super.initState();
    if (UserSession.isAdmin) {
      _loadAll();
    } else {
      isLoading = false;
      errorMessage = 'admin_access_denied'.tr();
    }
  }

  Future<void> _loadAll() async {
    if (mounted) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      final results = await Future.wait([
        AdminService.getDashboard(),
        AdminService.getUsers(),
        AdminService.getPlaces(),
        AdminService.getReviews(),
      ]);
      if (!mounted) return;
      setState(() {
        dashboard = Map<String, dynamic>.from(results[0] as Map);
        users = List<Map<String, dynamic>>.from(results[1] as List);
        places = List<Map<String, dynamic>>.from(results[2] as List);
        reviews = List<Map<String, dynamic>>.from(results[3] as List);
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        errorMessage = 'admin_load_error'.tr();
      });
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            textDirection: textDirection,
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
          ),
        ),
      );
  }

  Future<bool> _confirm(String title, String body) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => Directionality(
            textDirection: textDirection,
            child: AlertDialog(
              title: Text(title),
              content: Text(body),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text('cancel'.tr()),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text('confirm'.tr()),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    if (!UserSession.isAdmin) {
      return Directionality(
        textDirection: textDirection,
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            backgroundColor: AppColors.background,
            title: Text('admin_dashboard'.tr()),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'admin_access_denied'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 17,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Directionality(
      textDirection: textDirection,
      child: DefaultTabController(
        length: 5,
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            backgroundColor: AppColors.background,
            elevation: 0,
            centerTitle: true,
            leading: IconButton(
              onPressed: () => Navigator.pop(context),
              icon: Icon(
                isArabic
                    ? Icons.arrow_forward_ios_rounded
                    : Icons.arrow_back_ios_new_rounded,
                color: AppColors.green,
              ),
            ),
            title: Text(
              'admin_dashboard'.tr(),
              style: const TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.bold,
              ),
            ),
            actions: [
              IconButton(
                onPressed: _loadAll,
                icon: const Icon(Icons.refresh_rounded, color: AppColors.green),
              ),
            ],
            bottom: TabBar(
              isScrollable: true,
              labelColor: AppColors.green,
              indicatorColor: AppColors.green,
              tabs: [
                Tab(text: 'admin_overview'.tr()),
                Tab(text: 'admin_places'.tr()),
                Tab(text: 'admin_users'.tr()),
                Tab(text: 'admin_reviews'.tr()),
                Tab(
                  text: isArabic ? 'المحتوى والمراجع' : 'Content and sources',
                ),
              ],
            ),
          ),
          body: isLoading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.green),
                )
              : errorMessage != null
              ? _buildError()
              : TabBarView(
                  children: [
                    _buildOverview(),
                    _buildPlaces(),
                    _buildUsers(),
                    _buildReviews(),
                    _buildContent(),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    const sections = [
      ('research', 'ملخصات المعالم ومراجعها', 'Landmark summaries and sources'),
      ('shops', 'منافذ شراء التراث', 'Heritage shops'),
      ('links', 'ربط المنتجات بالمتاجر', 'Product shop links'),
      ('categories', 'تصنيفات التراث', 'Heritage categories'),
      ('items', 'عناصر التراث', 'Heritage items'),
      ('images', 'الصور الإضافية للمعالم', 'Place galleries'),
      ('people', 'الشخصيات المرتبطة بالمعالم', 'Associated people'),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final section in sections)
          Card(
            child: ListTile(
              title: Text(isArabic ? section.$2 : section.$3),
              leading: const Icon(Icons.edit_note),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AdminContentScreen(resource: section.$1),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.admin_panel_settings_outlined,
              color: AppColors.textMuted,
              size: 58,
            ),
            const SizedBox(height: 14),
            Text(
              errorMessage!,
              textDirection: textDirection,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            OutlinedButton(onPressed: _loadAll, child: Text('retry'.tr())),
          ],
        ),
      ),
    );
  }

  Widget _buildOverview() {
    final stats = Map<String, dynamic>.from(dashboard['stats'] ?? {});
    final recent = List<Map<String, dynamic>>.from(
      (dashboard['recent_reviews'] as List? ?? []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );

    final cards = <Map<String, dynamic>>[
      {
        'label': 'admin_stat_users'.tr(),
        'value': stats['users'] ?? 0,
        'icon': Icons.people_alt_outlined,
      },
      {
        'label': 'admin_stat_places'.tr(),
        'value': stats['places'] ?? 0,
        'icon': Icons.place_outlined,
      },
      {
        'label': 'admin_stat_reviews'.tr(),
        'value': stats['reviews'] ?? 0,
        'icon': Icons.star_outline_rounded,
      },
      {
        'label': 'admin_stat_favorites'.tr(),
        'value': stats['favorites'] ?? 0,
        'icon': Icons.favorite_border_rounded,
      },
      {
        'label': 'admin_stat_heritage'.tr(),
        'value': stats['heritage_items'] ?? 0,
        'icon': Icons.museum_outlined,
      },
      {
        'label': 'admin_stat_average'.tr(),
        'value':
            double.tryParse(stats['average_rating']?.toString() ?? '')
                ?.toStringAsFixed(1) ??
            '0.0',
        'icon': Icons.analytics_outlined,
      },
    ];

    return RefreshIndicator(
      color: AppColors.green,
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Align(
            alignment: isArabic ? Alignment.centerRight : Alignment.centerLeft,
            child: Text(
              '${'admin_welcome'.tr()} ${UserSession.userName}',
              textDirection: textDirection,
              style: const TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.bold,
                fontSize: 22,
              ),
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = width >= 900 ? 3 : (width >= 560 ? 2 : 2);
              final itemWidth = (width - ((columns - 1) * 12)) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: cards
                    .map(
                      (item) => SizedBox(
                        width: itemWidth,
                        child: _statCard(
                          item['label'].toString(),
                          item['value'].toString(),
                          item['icon'] as IconData,
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
          const SizedBox(height: 24),
          _sectionTitle('admin_recent_reviews'.tr()),
          const SizedBox(height: 10),
          if (recent.isEmpty)
            _emptyBox('admin_no_recent_reviews'.tr())
          else
            ...recent.map(
              (item) => Card(
                color: Colors.white,
                child: ListTile(
                  leading: const Icon(
                    Icons.star_rounded,
                    color: AppColors.gold,
                  ),
                  title: Text(
                    isArabic
                        ? item['place_name']?.toString() ?? ''
                        : (item['place_name_en']
                                      ?.toString()
                                      .trim()
                                      .isNotEmpty ==
                                  true
                              ? item['place_name_en'].toString()
                              : item['place_name']?.toString() ?? ''),
                    textDirection: textDirection,
                  ),
                  subtitle: Text(
                    '${item['user_name'] ?? ''} • ${item['rating'] ?? 0}/5',
                    textDirection: textDirection,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        textDirection: textDirection,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.goldSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppColors.green),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: isArabic
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  label,
                  textDirection: textDirection,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlaces() {
    return RefreshIndicator(
      color: AppColors.green,
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Row(
            textDirection: textDirection,
            children: [
              Expanded(child: _sectionTitle('admin_manage_places'.tr())),
              FilledButton.icon(
                onPressed: () => _showPlaceForm(),
                icon: const Icon(Icons.add_rounded),
                label: Text('admin_add_place'.tr()),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (places.isEmpty)
            _emptyBox('admin_no_places'.tr())
          else
            ...places.map((place) {
              final id = int.tryParse(place['id']?.toString() ?? '') ?? 0;
              final name = isArabic
                  ? place['name']?.toString() ?? ''
                  : (place['name_en']?.toString().trim().isNotEmpty == true
                        ? place['name_en'].toString()
                        : place['name']?.toString() ?? '');
              return Card(
                color: Colors.white,
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(
                    name,
                    textDirection: textDirection,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${place['category'] ?? ''} • ${place['rating'] ?? 0}/5',
                    textDirection: textDirection,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'edit') {
                        await _showPlaceForm(place: place);
                      } else if (value == 'delete') {
                        final ok = await _confirm(
                          'admin_delete_place'.tr(),
                          'admin_delete_place_confirm'.tr(args: [name]),
                        );
                        if (!ok) return;
                        try {
                          await AdminService.deletePlace(id);
                          await _loadAll();
                        } catch (_) {
                          _showMessage('admin_operation_failed'.tr());
                        }
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'edit', child: Text('edit'.tr())),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('delete'.tr()),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _showPlaceForm({Map<String, dynamic>? place}) async {
    final fields = <String, TextEditingController>{
      for (final key in [
        'name',
        'name_en',
        'description',
        'description_en',
        'category',
        'image',
        'latitude',
        'longitude',
        'address',
        'address_en',
        'national_address',
        'national_address_en',
        'building_number',
        'district',
        'district_en',
        'city',
        'city_en',
        'postal_code',
        'additional_number',
        'historical_info',
        'historical_info_en',
      ])
        key: TextEditingController(text: place?[key]?.toString() ?? ''),
    };

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: textDirection,
        child: AlertDialog(
          title: Text(
            place == null ? 'admin_add_place'.tr() : 'admin_edit_place'.tr(),
          ),
          content: SizedBox(
            width: 620,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _formField(fields['name']!, 'admin_place_name_ar'.tr()),
                  _formField(fields['name_en']!, 'admin_place_name_en'.tr()),
                  _formField(
                    fields['description']!,
                    'admin_description_ar'.tr(),
                    maxLines: 3,
                  ),
                  _formField(
                    fields['description_en']!,
                    'admin_description_en'.tr(),
                    maxLines: 3,
                  ),
                  _formField(fields['category']!, 'admin_category'.tr()),
                  _formField(fields['image']!, 'admin_image'.tr()),
                  Row(
                    children: [
                      Expanded(
                        child: _formField(
                          fields['latitude']!,
                          'admin_latitude'.tr(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _formField(
                          fields['longitude']!,
                          'admin_longitude'.tr(),
                        ),
                      ),
                    ],
                  ),
                  _formField(fields['address']!, 'admin_address_ar'.tr()),
                  _formField(fields['address_en']!, 'admin_address_en'.tr()),
                  _formField(
                    fields['national_address']!,
                    'admin_national_address_ar'.tr(),
                  ),
                  _formField(
                    fields['national_address_en']!,
                    'admin_national_address_en'.tr(),
                  ),
                  _formField(
                    fields['building_number']!,
                    'admin_building_number'.tr(),
                  ),
                  _formField(fields['district']!, 'admin_district_ar'.tr()),
                  _formField(fields['district_en']!, 'admin_district_en'.tr()),
                  _formField(fields['city']!, 'admin_city_ar'.tr()),
                  _formField(fields['city_en']!, 'admin_city_en'.tr()),
                  _formField(fields['postal_code']!, 'admin_postal_code'.tr()),
                  _formField(
                    fields['additional_number']!,
                    'admin_additional_number'.tr(),
                  ),
                  _formField(
                    fields['historical_info']!,
                    'admin_history_ar'.tr(),
                    maxLines: 3,
                  ),
                  _formField(
                    fields['historical_info_en']!,
                    'admin_history_en'.tr(),
                    maxLines: 3,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text('cancel'.tr()),
            ),
            FilledButton(
              onPressed: () async {
                if (fields['name']!.text.trim().isEmpty ||
                    fields['description']!.text.trim().isEmpty ||
                    fields['category']!.text.trim().isEmpty) {
                  return;
                }
                try {
                  final payload = {
                    for (final entry in fields.entries)
                      entry.key: entry.value.text.trim(),
                  };
                  if (place == null) {
                    await AdminService.createPlace(payload);
                  } else {
                    await AdminService.updatePlace(
                      placeId: int.parse(place['id'].toString()),
                      payload: payload,
                    );
                  }
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (_) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(content: Text('admin_operation_failed'.tr())),
                    );
                  }
                }
              },
              child: Text('save'.tr()),
            ),
          ],
        ),
      ),
    );

    for (final controller in fields.values) {
      controller.dispose();
    }
    if (saved == true) {
      await _loadAll();
    }
  }

  Widget _formField(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        textDirection: textDirection,
        textAlign: isArabic ? TextAlign.right : TextAlign.left,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _buildUsers() {
    return RefreshIndicator(
      color: AppColors.green,
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _sectionTitle('admin_manage_users'.tr()),
          const SizedBox(height: 14),
          ...users.map((user) {
            final userId = int.tryParse(user['id']?.toString() ?? '') ?? 0;
            final role = user['role']?.toString() ?? 'user';
            final isSelf = userId == UserSession.userId;
            return Card(
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.goldSoft,
                  child: Icon(
                    role == 'admin'
                        ? Icons.admin_panel_settings_rounded
                        : Icons.person_outline_rounded,
                    color: AppColors.green,
                  ),
                ),
                title: Text(
                  user['name']?.toString() ?? '',
                  textDirection: textDirection,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${user['email'] ?? ''}\n${'admin_reviews_count'.tr()}: ${user['review_count'] ?? 0} • ${'admin_favorites_count'.tr()}: ${user['favorite_count'] ?? 0}',
                  textDirection: textDirection,
                ),
                isThreeLine: true,
                trailing: isSelf
                    ? Chip(label: Text('admin_you'.tr()))
                    : PopupMenuButton<String>(
                        onSelected: (newRole) async {
                          try {
                            await AdminService.updateUserRole(
                              userId: userId,
                              role: newRole,
                            );
                            await _loadAll();
                          } catch (_) {
                            _showMessage('admin_operation_failed'.tr());
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'user',
                            child: Text('admin_role_user'.tr()),
                          ),
                          PopupMenuItem(
                            value: 'admin',
                            child: Text('admin_role_admin'.tr()),
                          ),
                        ],
                        child: Chip(
                          label: Text(
                            role == 'admin'
                                ? 'admin_role_admin'.tr()
                                : 'admin_role_user'.tr(),
                          ),
                        ),
                      ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildReviews() {
    return RefreshIndicator(
      color: AppColors.green,
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _sectionTitle('admin_manage_reviews'.tr()),
          const SizedBox(height: 14),
          if (reviews.isEmpty)
            _emptyBox('admin_no_reviews'.tr())
          else
            ...reviews.map((review) {
              final id = int.tryParse(review['id']?.toString() ?? '') ?? 0;
              final placeName = isArabic
                  ? review['place_name']?.toString() ?? ''
                  : (review['place_name_en']?.toString().trim().isNotEmpty ==
                            true
                        ? review['place_name_en'].toString()
                        : review['place_name']?.toString() ?? '');
              return Card(
                color: Colors.white,
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: isArabic
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      Row(
                        textDirection: textDirection,
                        children: [
                          Expanded(
                            child: Text(
                              placeName,
                              textDirection: textDirection,
                              style: const TextStyle(
                                color: AppColors.green,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const Icon(Icons.star_rounded, color: AppColors.gold),
                          Text(' ${review['rating'] ?? 0}/5'),
                          IconButton(
                            tooltip: 'delete'.tr(),
                            onPressed: () async {
                              final ok = await _confirm(
                                'admin_delete_review'.tr(),
                                'admin_delete_review_confirm'.tr(),
                              );
                              if (!ok) return;
                              try {
                                await AdminService.deleteReview(id);
                                await _loadAll();
                              } catch (_) {
                                _showMessage('admin_operation_failed'.tr());
                              }
                            },
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: Colors.redAccent,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${review['user_name'] ?? ''} • ${review['user_email'] ?? ''}',
                        textDirection: textDirection,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                      if ((review['comment']?.toString() ?? '')
                          .trim()
                          .isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          review['comment'].toString(),
                          textDirection: textDirection,
                          textAlign: isArabic
                              ? TextAlign.right
                              : TextAlign.left,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        review['created_at']?.toString() ?? '',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Align(
      alignment: isArabic ? Alignment.centerRight : Alignment.centerLeft,
      child: Text(
        title,
        textDirection: textDirection,
        style: const TextStyle(
          color: AppColors.green,
          fontWeight: FontWeight.bold,
          fontSize: 20,
        ),
      ),
    );
  }

  Widget _emptyBox(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        textDirection: textDirection,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.textSecondary),
      ),
    );
  }
}
