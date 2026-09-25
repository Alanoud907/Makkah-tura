// ============================================================================
// الملف: external_content_service.dart
// الوظيفة: جلب وعرض المحتوى الإثرائي الخارجي من Wikipedia وWikimedia.
// الأقسام/المسؤوليات الرئيسية:
// - مصادر Wikipedia
// - صور Wikimedia
// - نماذج المحتوى الخارجي
// - واجهة ExternalContentSection
// ============================================================================
import 'dart:async';
import 'dart:ui' as ui;
import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:wikimedia_commons_search/wikimedia_commons_search.dart';
import 'package:wikipedia/wikipedia.dart';

import '../core/app_theme.dart';
import '../core/app_widgets.dart';

class ExternalPlaceSource {
  final String wikipediaArabicTitle;
  final String wikipediaEnglishQuery;
  final String commonsQuery;

  const ExternalPlaceSource({
    required this.wikipediaArabicTitle,
    required this.wikipediaEnglishQuery,
    required this.commonsQuery,
  });

  Uri get wikipediaArabicUri {
    final title = Uri.encodeComponent(
      wikipediaArabicTitle.replaceAll(' ', '_'),
    );
    return Uri.parse('https://ar.wikipedia.org/wiki/$title');
  }

  Uri get wikipediaEnglishUri {
    final title = Uri.encodeComponent(
      wikipediaEnglishQuery.replaceAll(' ', '_'),
    );
    return Uri.parse('https://en.wikipedia.org/wiki/$title');
  }

  Uri get commonsSearchUri {
    return Uri.parse(
      'https://commons.wikimedia.org/wiki/Special:MediaSearch'
      '?type=image&search=${Uri.encodeQueryComponent(commonsQuery)}',
    );
  }
}

class ExternalWikipediaContent {
  final String title;
  final String description;
  final String extract;
  final Uri sourceUri;

  const ExternalWikipediaContent({
    required this.title,
    required this.description,
    required this.extract,
    required this.sourceUri,
  });
}

class ExternalImageContent {
  final String title;
  final String thumbnailUrl;
  final String license;
  final String description;
  final Uri sourceUri;

  const ExternalImageContent({
    required this.title,
    required this.thumbnailUrl,
    required this.license,
    required this.description,
    required this.sourceUri,
  });
}

class ExternalPlaceContent {
  final ExternalPlaceSource source;
  final ExternalWikipediaContent? wikipedia;
  final List<ExternalImageContent> images;

  const ExternalPlaceContent({
    required this.source,
    required this.wikipedia,
    required this.images,
  });
}

class ExternalContentService {
  ExternalContentService._();

  static final Map<String, ExternalPlaceContent> _cache = {};

  static const Map<String, ExternalPlaceSource> sources = {
    'المسجد الحرام': ExternalPlaceSource(
      wikipediaArabicTitle: 'المسجد الحرام',
      wikipediaEnglishQuery: 'Masjid al-Haram',
      commonsQuery: 'Masjid al-Haram Makkah',
    ),
    'غار حراء': ExternalPlaceSource(
      wikipediaArabicTitle: 'غار حراء',
      wikipediaEnglishQuery: 'Hira Cave',
      commonsQuery: 'Cave of Hira Makkah',
    ),
    'جبل النور': ExternalPlaceSource(
      wikipediaArabicTitle: 'جبل النور',
      wikipediaEnglishQuery: 'Jabal al-Nour',
      commonsQuery: 'Jabal al-Nour Makkah',
    ),
    'جبل ثور': ExternalPlaceSource(
      wikipediaArabicTitle: 'جبل ثور',
      wikipediaEnglishQuery: 'Jabal Thawr Makkah',
      commonsQuery: 'Jabal Thawr Makkah',
    ),
    'مسجد التنعيم': ExternalPlaceSource(
      wikipediaArabicTitle: 'مسجد التنعيم',
      wikipediaEnglishQuery: 'Masjid at-Taneem',
      commonsQuery: 'Masjid Aisha Taneem Makkah',
    ),
    'مسجد الجن': ExternalPlaceSource(
      wikipediaArabicTitle: 'مسجد الجن',
      wikipediaEnglishQuery: 'Mosque of the Jinn',
      commonsQuery: 'Masjid al-Jinn Makkah',
    ),
    'جبل أبي قبيس': ExternalPlaceSource(
      wikipediaArabicTitle: 'جبل أبي قبيس',
      wikipediaEnglishQuery: 'Abu Qubays (mountain)',
      commonsQuery: 'Jabal Abu Qubays Makkah',
    ),
    'مقبرة المعلاة': ExternalPlaceSource(
      wikipediaArabicTitle: 'مقبرة المعلاة',
      wikipediaEnglishQuery: "Jannat al-Mu'alla",
      commonsQuery: 'Jannat al-Mualla Makkah',
    ),
    'مسجد البيعة': ExternalPlaceSource(
      wikipediaArabicTitle: 'مسجد البيعة',
      wikipediaEnglishQuery: "Bay'ah Mosque",
      commonsQuery: 'Masjid al-Bayah Makkah',
    ),
    'مسجد نمرة': ExternalPlaceSource(
      wikipediaArabicTitle: 'مسجد نمرة',
      wikipediaEnglishQuery: 'Namirah Mosque',
      commonsQuery: 'Namirah Mosque Arafat Makkah',
    ),
    'جبل الرحمة': ExternalPlaceSource(
      wikipediaArabicTitle: 'جبل عرفة',
      wikipediaEnglishQuery: 'Mount Arafat',
      commonsQuery: 'Jabal Rahmah Arafat Makkah',
    ),
    'مسجد الخيف': ExternalPlaceSource(
      wikipediaArabicTitle: 'مسجد الخيف',
      wikipediaEnglishQuery: 'Al-Khayf Mosque',
      commonsQuery: 'Al Khayf Mosque Mina Makkah',
    ),
    'مزدلفة': ExternalPlaceSource(
      wikipediaArabicTitle: 'مزدلفة',
      wikipediaEnglishQuery: 'Muzdalifah',
      commonsQuery: 'Muzdalifah Makkah Hajj',
    ),
    'أبراج البيت': ExternalPlaceSource(
      wikipediaArabicTitle: 'أبراج البيت',
      wikipediaEnglishQuery: 'The Clock Towers',
      commonsQuery: 'Abraj Al Bait Makkah Clock Tower',
    ),
  };

  static ExternalPlaceSource? sourceFor(String placeName) {
    return sources[placeName];
  }

  static Future<ExternalPlaceContent> load({
    required String placeName,
    required String languageCode,
  }) async {
    final source = sources[placeName];

    if (source == null) {
      throw Exception('No external source configuration for $placeName');
    }

    final cacheKey = '$languageCode::$placeName';
    final cached = _cache[cacheKey];
    if (cached != null) {
      return cached;
    }

    final wikipediaFuture = languageCode == 'ar'
        ? _loadArabicWikipedia(source)
        : _loadEnglishWikipedia(source);

    final results = await Future.wait([
      wikipediaFuture,
      _loadCommonsImages(source),
    ]);

    final content = ExternalPlaceContent(
      source: source,
      wikipedia: results[0] as ExternalWikipediaContent?,
      images: results[1] as List<ExternalImageContent>,
    );

    _cache[cacheKey] = content;
    return content;
  }

  static Future<ExternalWikipediaContent?> _loadEnglishWikipedia(
    ExternalPlaceSource source,
  ) async {
    try {
      final wikipedia = Wikipedia();
      final result = await wikipedia
          .searchQuery(searchQuery: source.wikipediaEnglishQuery, limit: 1)
          .timeout(const Duration(seconds: 8));

      final results = result?.query?.search ?? [];
      if (results.isEmpty || results.first.pageid == null) {
        return null;
      }

      final match = results.first;
      final sourceUri = Uri.parse(
        'https://en.wikipedia.org/?curid=${match.pageid}',
      );

      final packageSummary = await wikipedia
          .searchSummaryWithPageId(pageId: match.pageid!)
          .timeout(const Duration(seconds: 8));

      if (packageSummary != null) {
        return ExternalWikipediaContent(
          title: packageSummary.title?.trim().isNotEmpty == true
              ? packageSummary.title!.trim()
              : source.wikipediaEnglishQuery,
          description: packageSummary.description?.trim() ?? '',
          extract: packageSummary.extract?.trim() ?? '',
          sourceUri: sourceUri,
        );
      }

      return await _loadWikipediaRestSummary(
        languageCode: 'en',
        title: match.title?.trim().isNotEmpty == true
            ? match.title!.trim()
            : source.wikipediaEnglishQuery,
        fallbackUri: sourceUri,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<ExternalWikipediaContent?> _loadWikipediaRestSummary({
    required String languageCode,
    required String title,
    required Uri fallbackUri,
  }) async {
    try {
      final encodedTitle = Uri.encodeComponent(title.replaceAll(' ', '_'));
      final uri = Uri.parse(
        'https://$languageCode.wikipedia.org/api/rest_v1/page/summary/$encodedTitle',
      );

      final response = await http.get(uri).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final contentUrls = data['content_urls'];
      final desktop = contentUrls is Map<String, dynamic>
          ? contentUrls['desktop']
          : null;
      final pageUrl = desktop is Map<String, dynamic>
          ? desktop['page']?.toString()
          : null;

      return ExternalWikipediaContent(
        title: data['title']?.toString().trim() ?? title,
        description: data['description']?.toString().trim() ?? '',
        extract: data['extract']?.toString().trim() ?? '',
        sourceUri: Uri.tryParse(pageUrl ?? '') ?? fallbackUri,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<ExternalWikipediaContent?> _loadArabicWikipedia(
    ExternalPlaceSource source,
  ) async {
    return _loadWikipediaRestSummary(
      languageCode: 'ar',
      title: source.wikipediaArabicTitle,
      fallbackUri: source.wikipediaArabicUri,
    );
  }

  static Future<List<ExternalImageContent>> _loadCommonsImages(
    ExternalPlaceSource source,
  ) async {
    final commons = WikimediaCommons();

    try {
      final images = await commons
          .searchImages(source.commonsQuery)
          .timeout(const Duration(seconds: 10));

      final result = <ExternalImageContent>[];
      final seen = <String>{};

      for (final image in images) {
        final thumbnail = image.url.toString().trim();
        if (thumbnail.isEmpty || seen.contains(thumbnail)) {
          continue;
        }

        seen.add(thumbnail);
        result.add(
          ExternalImageContent(
            title: image.title.toString().trim(),
            thumbnailUrl: thumbnail,
            license: image.license.toString().trim(),
            description: image.description.toString().trim(),
            sourceUri: _commonsFileUri(image.title.toString()),
          ),
        );

        if (result.length == 6) {
          break;
        }
      }

      return result;
    } catch (_) {
      return [];
    } finally {
      commons.dispose();
    }
  }

  static Uri _commonsFileUri(String title) {
    final normalized = title.startsWith('File:') ? title.substring(5) : title;
    return Uri.parse(
      'https://commons.wikimedia.org/wiki/File:${Uri.encodeComponent(normalized.replaceAll(' ', '_'))}',
    );
  }
}

class ExternalContentSection extends StatefulWidget {
  final String placeName;

  const ExternalContentSection({super.key, required this.placeName});

  @override
  State<ExternalContentSection> createState() => _ExternalContentSectionState();
}

class _ExternalContentSectionState extends State<ExternalContentSection> {
  Future<ExternalPlaceContent>? _future;
  String? _futureKey;

  bool get isArabic => context.locale.languageCode == 'ar';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final key = '${context.locale.languageCode}::${widget.placeName}';

    if (_future == null || _futureKey != key) {
      _futureKey = key;
      _future = ExternalContentService.load(
        placeName: widget.placeName,
        languageCode: context.locale.languageCode,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ExternalPlaceContent>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildLoading();
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return _buildFallback();
        }

        final content = snapshot.data!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            const SizedBox(height: AppSpacing.md),
            if (content.wikipedia != null)
              _buildWikipediaCard(content.wikipedia!),
            if (content.wikipedia != null && content.images.isNotEmpty)
              const SizedBox(height: AppSpacing.md),
            if (content.images.isNotEmpty) _buildImages(content.images),
            if (content.wikipedia == null && content.images.isEmpty)
              _buildFallbackBody(content.source),
          ],
        );
      },
    );
  }

  Widget _buildHeader() {
    return AppSectionTitle(
      title: 'external_content'.tr(),
      subtitle: 'external_content_subtitle'.tr(),
    );
  }

  Widget _buildLoading() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(),
        const SizedBox(height: AppSpacing.md),
        AppSkeleton(
          enabled: true,
          child: Column(
            children: [
              AppCard(child: SizedBox(height: 105, width: double.infinity)),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(child: AppCard(child: SizedBox(height: 150))),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: AppCard(child: SizedBox(height: 150))),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWikipediaCard(ExternalWikipediaContent wikipedia) {
    final extract = wikipedia.extract.trim();
    final shortExtract = extract.length > 360
        ? '${extract.substring(0, 360).trim()}…'
        : extract;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: isArabic
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Row(
            textDirection: isArabic
                ? ui.TextDirection.rtl
                : ui.TextDirection.ltr,
            children: [
              const Icon(Icons.menu_book_rounded, color: AppColors.green),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'wikipedia_source'.tr(),
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (wikipedia.title.isNotEmpty)
            Text(
              wikipedia.title,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.green,
              ),
            ),
          if (wikipedia.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              wikipedia.description,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.textSecondary, height: 1.5),
            ),
          ],
          if (shortExtract.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              shortExtract,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.text, height: 1.65),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: isArabic ? Alignment.centerRight : Alignment.centerLeft,
            child: AppLinkButton(
              label: 'wikipedia_read_more'.tr(),
              uri: wikipedia.sourceUri,
              icon: Icons.open_in_new_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImages(List<ExternalImageContent> images) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'additional_images'.tr(),
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800, color: AppColors.text),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'wikimedia_images_subtitle'.tr(),
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textSecondary, height: 1.5),
          ),
          const SizedBox(height: AppSpacing.md),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: images.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: AppSpacing.md,
              mainAxisSpacing: AppSpacing.md,
              childAspectRatio: 1.15,
            ),
            itemBuilder: (context, index) {
              final image = images[index];
              return InkWell(
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: () => _showImageDetails(image),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AppNetworkImage(
                      url: image.thumbnailUrl,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .65),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          image.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: isArabic
                              ? TextAlign.right
                              : TextAlign.left,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: Colors.white, height: 1.3),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFallback() {
    final source = ExternalContentService.sourceFor(widget.placeName);
    if (source == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(),
        const SizedBox(height: AppSpacing.md),
        _buildFallbackBody(source),
      ],
    );
  }

  Widget _buildFallbackBody(ExternalPlaceSource source) {
    return AppCard(
      child: Column(
        children: [
          const Icon(Icons.public_rounded, size: 42, color: AppColors.green),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'external_content_unavailable'.tr(),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              AppLinkButton(
                label: 'wikipedia_source'.tr(),
                uri: isArabic
                    ? source.wikipediaArabicUri
                    : source.wikipediaEnglishUri,
                icon: Icons.menu_book_outlined,
              ),
              AppLinkButton(
                label: 'wikimedia_commons'.tr(),
                uri: source.commonsSearchUri,
                icon: Icons.photo_library_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showImageDetails(ExternalImageContent image) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          contentPadding: const EdgeInsets.all(AppSpacing.md),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppNetworkImage(
                url: image.thumbnailUrl,
                height: 240,
                width: double.infinity,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                image.title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (image.description.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  image.description,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.textSecondary, height: 1.5),
                ),
              ],
              if (image.license.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '${'image_license'.tr()}: ${image.license}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: AppColors.textSecondary),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              AppLinkButton(
                label: 'view_source'.tr(),
                uri: image.sourceUri,
                icon: Icons.open_in_new_rounded,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('ok'.tr()),
            ),
          ],
        );
      },
    );
  }
}
