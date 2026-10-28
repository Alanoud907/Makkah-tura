// عرض ملخصات محفوظة ومراجعها، ومنافذ الشراء الخاصة بكل عنصر تراثي.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';
import '../core/app_theme.dart';
import '../core/app_widgets.dart';

class ReviewedContentSection extends StatefulWidget {
  final int id;
  final bool shops;
  const ReviewedContentSection({
    super.key,
    required this.id,
    this.shops = false,
  });
  @override
  State<ReviewedContentSection> createState() => _ReviewedContentSectionState();
}

class _ReviewedContentSectionState extends State<ReviewedContentSection> {
  late Future<Map<String, dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant ReviewedContentSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id || oldWidget.shops != widget.shops) {
      _future = _load();
    }
  }

  Future<Map<String, dynamic>> _load() async {
    final path = widget.shops
        ? '/heritage/${widget.id}/shops'
        : '/places/${widget.id}/research';
    final response = await http
        .get(Uri.parse('${ApiConfig.baseUrl}$path'))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Content unavailable');
    }
    final data = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    if (data['success'] != true) {
      throw Exception('Content unavailable');
    }
    return data;
  }

  bool get ar => context.locale.languageCode == 'ar';
  String local(Map<String, dynamic> row, String field) {
    final translated = row['${field}_${ar ? 'ar' : 'en'}']?.toString() ?? '';
    return translated.trim().isNotEmpty
        ? translated
        : row['${field}_ar']?.toString() ?? '';
  }

  Future<void> open(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        showLinkError();
      }
    } catch (_) {
      if (mounted) {
        showLinkError();
      }
    }
  }

  void showLinkError() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ar ? 'تعذر فتح الرابط' : 'Unable to open link')),
    );
  }

  Widget link(String label, String? url) {
    if (url == null || url.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      onPressed: () => open(url),
      icon: const Icon(Icons.open_in_new),
      label: Text(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.shops
                ? (ar
                      ? 'أماكن شراء المنتجات التراثية'
                      : 'Where to buy heritage products')
                : (ar
                      ? 'ملخص المعلم ومراجعه'
                      : 'Landmark summary and references'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.green,
            ),
          ),
          const SizedBox(height: 12),
          FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Column(
                  children: [
                    Text(
                      ar
                          ? 'تعذر تحميل المعلومات'
                          : 'Unable to load information',
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _future = _load();
                      }),
                      child: Text(ar ? 'إعادة المحاولة' : 'Retry'),
                    ),
                  ],
                );
              }
              final data = snapshot.data!;
              final raw = widget.shops
                  ? (data['shops'] as List? ?? [])
                  : (data['research'] == null ? [] : [data['research']]);
              if (raw.isEmpty) {
                return Text(
                  ar
                      ? 'لا توجد معلومات موثقة مضافة حتى الآن.'
                      : 'No verified information has been added yet.',
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final value in raw) ...[
                    Builder(
                      builder: (context) {
                        final row = Map<String, dynamic>.from(value as Map);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.shops) ...[
                              Text(
                                local(row, 'name'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(local(row, 'address')),
                              Text(
                                local(row, 'notes'),
                                style: const TextStyle(height: 1.6),
                              ),
                              link(
                                ar ? 'المتجر' : 'Store',
                                row['website_url']?.toString(),
                              ),
                              link(
                                ar ? 'الموقع على الخريطة' : 'Map location',
                                row['maps_url']?.toString(),
                              ),
                            ] else
                              Text(
                                local(row, 'summary'),
                                style: const TextStyle(height: 1.8),
                              ),
                            link(
                              '${ar ? 'المصدر' : 'Source'}: ${row['source_name'] ?? ''}',
                              row['source_url']?.toString(),
                            ),
                            Text(
                              '${ar ? 'تاريخ مراجعة المصدر' : 'Source checked on'}: ${row['checked_on'] ?? ''}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const Divider(height: 24),
                  ],
                  if (widget.shops)
                    Text(
                      ar
                          ? 'تحققي من توفر المنتج لدى المتجر قبل الزيارة أو الطلب.'
                          : 'Check product availability with the seller before visiting or ordering.',
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
