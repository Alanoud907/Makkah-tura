// ============================================================================
// الملف: place_details_screen.dart
// الوظيفة: عرض التفاصيل الكاملة للمعلم والتفاعلات التابعة له.
// الأقسام/المسؤوليات الرئيسية:
// - معلومات المعلم ووصفه ومعلوماته التاريخية
// - الصورة الرئيسية ومعرض الصور المتعددة
// - التقييم والعنوان الوطني وتفاصيله
// - الشخصيات المرتبطة بالمعلم
// - المفضلة والخريطة والمحتوى الخارجي
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/app_widgets.dart';
import '../../models/place_model.dart';
import '../../services/auth_service.dart';
import '../../services/external_content_service.dart';
import '../../services/places_service.dart';
import '../map/map_screen.dart';

class PlaceDetailsScreen extends StatefulWidget {
  final Place? place;

  // القيم القديمة باقية حتى لا تنكسر أي شاشة قديمة تستدعي الشاشة مباشرة.
  final String? placeName;
  final String? description;
  final String? image;
  final String? category;

  const PlaceDetailsScreen({
    super.key,
    this.place,
    this.placeName,
    this.description,
    this.image,
    this.category,
  });

  String get displayName => place?.name ?? placeName ?? '';
  String get displayDescription => place?.description ?? description ?? '';
  String get displayImage => place?.image ?? image ?? '';
  String get displayCategory => place?.category ?? category ?? '';

  @override
  State<PlaceDetailsScreen> createState() => _PlaceDetailsScreenState();
}

class _PlaceDetailsScreenState extends State<PlaceDetailsScreen> {
  List<PlacePerson> people = [];
  bool isLoadingPeople = false;
  bool peopleLoadFailed = false;

  List<PlaceReview> reviews = [];
  bool isLoadingReviews = false;
  bool reviewLoadFailed = false;
  bool isSubmittingReview = false;
  double currentRating = 0;
  int currentReviewCount = 0;
  double? currentUserRating;
  String currentUserComment = '';
  String? reviewActionError;

  bool favorite = false;
  bool isFavoriteLoading = false;

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  @override
  void initState() {
    super.initState();

    currentRating = widget.place?.rating ?? 0;
    currentReviewCount = widget.place?.reviewCount ?? 0;

    if (widget.place != null && widget.place!.id > 0) {
      _loadPeople();
      _loadReviews();
      _loadFavorite();
    }
  }

  Future<void> _loadPeople() async {
    setState(() {
      isLoadingPeople = true;
      peopleLoadFailed = false;
    });

    try {
      final result = await PlacePeopleService.getPeople(widget.place!.id);

      if (!mounted) return;

      setState(() {
        people = result;
        isLoadingPeople = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        people = [];
        isLoadingPeople = false;
        peopleLoadFailed = true;
      });
    }
  }

  // =========================================================
  // النصوص المترجمة
  // =========================================================

  String get translatedPlaceName {
    if (widget.place != null) {
      return widget.place!.localizedName(isArabic);
    }

    switch (widget.displayName) {
      case 'المسجد الحرام':
        return 'masjid_haram'.tr();
      case 'غار حراء':
        return 'ghaar_hiraa'.tr();
      case 'جبل النور':
        return 'jabal_alnoor'.tr();
      case 'جبل ثور':
        return 'jabal_thawr'.tr();
      case 'مسجد التنعيم':
        return 'masjid_al_taneem'.tr();
      case 'مسجد الجن':
        return 'masjid_al_jinn'.tr();
      case 'جبل أبي قبيس':
        return 'jabal_abu_qubais'.tr();
      case 'مقبرة المعلاة':
        return 'jannat_al_mualla'.tr();
      case 'مسجد البيعة':
        return 'al_bayah_mosque'.tr();
      default:
        return widget.displayName;
    }
  }

  String get translatedDescription {
    if (widget.place != null) {
      return widget.place!.localizedDescription(isArabic);
    }

    if (isArabic) {
      return widget.displayDescription;
    }

    switch (widget.displayDescription) {
      case 'معلم مكة الأبرز':
        return 'masjid_haram_description'.tr();
      case 'رحلة في التاريخ':
        return 'ghaar_hiraa_description'.tr();
      case 'من معالم مكة':
        return 'jabal_alnoor_description'.tr();
      case 'مَعلم تاريخي':
        return 'jabal_thawr_description'.tr();
      default:
        return widget.displayDescription;
    }
  }

  String get translatedCategory {
    switch (widget.displayCategory) {
      case 'دينية':
        return 'category_religious'.tr();
      case 'تاريخية':
        return 'category_historical'.tr();
      case 'طبيعية':
        return 'category_natural'.tr();
      case 'تراثية':
        return 'category_heritage'.tr();
      case 'معمارية':
        return 'category_architectural'.tr();
      case 'الكل':
        return 'category_all'.tr();
      default:
        return widget.displayCategory;
    }
  }

  // =========================================================
  // المفضلة
  // =========================================================

  Future<void> _loadFavorite() async {
    final place = widget.place;
    final userId = UserSession.userId;

    if (place == null || userId == null) return;

    try {
      await FavoritesService.ensureLoaded(userId);
      if (!mounted) return;
      setState(() {
        favorite = FavoritesService.isFavorite(place.id);
      });
    } catch (_) {
      // لا نمنع فتح تفاصيل المعلم إذا تعذر تحميل المفضلة.
    }
  }

  Future<void> toggleFavorite() async {
    final place = widget.place;
    final userId = UserSession.userId;

    if (isFavoriteLoading) return;

    if (place == null || userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('login_required_for_favorite'.tr())),
      );
      return;
    }

    setState(() {
      isFavoriteLoading = true;
    });

    try {
      final added = await FavoritesService.toggleFavorite(
        userId: userId,
        placeId: place.id,
      );

      if (!mounted) return;
      setState(() {
        favorite = added;
      });

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added ? 'favorite_added'.tr() : 'favorite_removed'.tr(),
            textDirection: textDirection,
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('favorite_update_error'.tr())));
    } finally {
      if (mounted) {
        setState(() {
          isFavoriteLoading = false;
        });
      }
    }
  }

  // =========================================================
  // التقييمات
  // =========================================================

  Future<void> _loadReviews() async {
    final place = widget.place;
    if (place == null) return;

    setState(() {
      isLoadingReviews = true;
      reviewLoadFailed = false;
    });

    try {
      final summary = await PlaceReviewService.getReviews(placeId: place.id);

      if (!mounted) return;
      setState(() {
        currentRating = summary.rating;
        currentReviewCount = summary.reviewCount;
        currentUserRating = summary.currentUserRating;
        currentUserComment = summary.currentUserComment;
        reviews = summary.reviews;
        isLoadingReviews = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        isLoadingReviews = false;
        reviewLoadFailed = true;
      });
    }
  }

  Future<void> _openRatingDialog() async {
    final place = widget.place;
    final userId = UserSession.userId;

    if (place == null || userId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('login_required_for_rating'.tr())));
      return;
    }

    double selectedRating = currentUserRating ?? 0;
    final commentController = TextEditingController(text: currentUserComment);

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                'rate_this_place'.tr(),
                textDirection: textDirection,
                textAlign: isArabic ? TextAlign.right : TextAlign.left,
              ),
              content: Directionality(
                textDirection: textDirection,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: isArabic
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.start,
                  children: [
                    Text('your_rating'.tr()),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(5, (index) {
                        final value = index + 1.0;
                        return IconButton(
                          onPressed: () {
                            setDialogState(() {
                              selectedRating = value;
                            });
                          },
                          icon: Icon(
                            selectedRating >= value
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: AppColors.gold,
                            size: 34,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: commentController,
                      maxLines: 3,
                      maxLength: 1000,
                      textDirection: textDirection,
                      textAlign: isArabic ? TextAlign.right : TextAlign.left,
                      decoration: InputDecoration(
                        labelText: 'rating_comment_optional'.tr(),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text('cancel'.tr()),
                ),
                FilledButton(
                  onPressed: selectedRating <= 0
                      ? null
                      : () => Navigator.pop(dialogContext, {
                          'rating': selectedRating,
                          'comment': commentController.text.trim(),
                        }),
                  child: Text('save_rating'.tr()),
                ),
              ],
            );
          },
        );
      },
    );

    commentController.dispose();

    if (result == null || !mounted) return;

    setState(() {
      isSubmittingReview = true;
      reviewActionError = null;
    });

    try {
      final summary = await PlaceReviewService.submitReview(
        placeId: place.id,
        rating: (result['rating'] as num).toDouble(),
        comment: result['comment']?.toString() ?? '',
      );

      if (!mounted) return;
      setState(() {
        currentRating = summary.rating;
        currentReviewCount = summary.reviewCount;
        currentUserRating = summary.currentUserRating;
        currentUserComment = summary.currentUserComment;
        reviews = summary.reviews;
        reviewLoadFailed = false;
        reviewActionError = null;
      });
    } catch (e) {
      if (mounted) {
        final raw = e.toString();
        setState(() {
          reviewActionError =
              raw.contains('401') || raw.contains('SESSION_EXPIRED')
              ? 'session_expired_login_again'.tr()
              : 'review_save_error'.tr();
        });
        await _loadReviews();
      }
    } finally {
      if (mounted) {
        setState(() {
          isSubmittingReview = false;
        });
      }
    }
  }

  Widget _buildRatingSection() {
    if (widget.place == null) return const SizedBox.shrink();

    return AppCard(
      padding: const EdgeInsets.all(18),
      elevated: true,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        crossAxisAlignment: isArabic
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Row(
            textDirection: textDirection,
            children: [
              const Icon(Icons.star_rounded, color: AppColors.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'visitor_ratings'.tr(),
                  textDirection: textDirection,
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            textDirection: textDirection,
            children: [
              Directionality(
                textDirection: ui.TextDirection.ltr,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      currentRating.toStringAsFixed(1),
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      '/ 5',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                isArabic
                    ? '$currentReviewCount تقييم'
                    : '$currentReviewCount reviews',
                textDirection: textDirection,
                style: const TextStyle(color: AppColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: isSubmittingReview ? null : _openRatingDialog,
              icon: isSubmittingReview
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.rate_review_outlined),
              label: Text(
                currentUserRating == null
                    ? 'rate_this_place'.tr()
                    : 'edit_your_rating'.tr(),
              ),
            ),
          ),
          if (currentUserRating != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: isArabic
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Text(
                '${'your_saved_rating'.tr()}: ${currentUserRating!.toStringAsFixed(1)} / 5',
                textDirection: textDirection,
                textAlign: isArabic ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                  color: AppColors.green,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          if (reviewActionError != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: isArabic
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Text(
                reviewActionError!,
                textDirection: textDirection,
                textAlign: isArabic ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (isLoadingReviews) ...[
            const SizedBox(height: 16),
            const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            ),
          ] else if (reviewLoadFailed) ...[
            const SizedBox(height: 8),
            Align(
              alignment: isArabic
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _loadReviews,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text('retry'.tr()),
              ),
            ),
          ] else if (reviews.isEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'no_reviews_yet'.tr(),
              textDirection: textDirection,
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ] else ...[
            const Divider(height: 30),
            Text(
              'recent_reviews'.tr(),
              textDirection: textDirection,
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            ...reviews.take(5).map((review) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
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
                            review.userName.trim().isEmpty
                                ? 'app_user'.tr()
                                : review.userName,
                            textDirection: textDirection,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const Icon(
                          Icons.star_rounded,
                          color: AppColors.gold,
                          size: 18,
                        ),
                        const SizedBox(width: 3),
                        Text(review.rating.toStringAsFixed(1)),
                      ],
                    ),
                    if (review.comment.trim().isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        review.comment,
                        textDirection: textDirection,
                        textAlign: isArabic ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // =========================================================
  // الصور المحلية والخارجية
  // =========================================================

  bool _isNetworkImage(String value) {
    return value.startsWith('http://') || value.startsWith('https://');
  }

  Widget _buildImage(
    String value, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.cover,
  }) {
    if (_isNetworkImage(value)) {
      return Image.network(
        value,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _imageFallback(width, height),
      );
    }

    return Image.asset(
      value,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, _, _) => _imageFallback(width, height),
    );
  }

  Widget _imageFallback(double? width, double? height) {
    return Container(
      width: width,
      height: height,
      color: AppColors.goldSoft,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_not_supported_outlined,
        color: AppColors.green,
      ),
    );
  }

  Widget _buildMainImage() {
    if (widget.displayImage.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: _buildImage(
        widget.displayImage,
        width: double.infinity,
        height: 230,
      ),
    );
  }

  Widget _buildGallery() {
    final mainImage = widget.displayImage.trim();
    final galleryImages = (widget.place?.images ?? const <String>[])
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty && item != mainImage)
        .toSet()
        .toList();

    if (galleryImages.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: isArabic
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          'additional_images'.tr(),
          textDirection: textDirection,
          textAlign: isArabic ? TextAlign.right : TextAlign.left,
          style: const TextStyle(
            color: AppColors.green,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            reverse: isArabic,
            itemCount: galleryImages.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, index) {
              return ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: _buildImage(
                  galleryImages[index],
                  width: 108,
                  height: 92,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // =========================================================
  // معلومات المعلم
  // =========================================================

  Widget _buildHistoricalInfo() {
    if (widget.place == null) {
      return const SizedBox.shrink();
    }

    final information = widget.place!.localizedHistoricalInfo(isArabic).trim();

    if (information.isEmpty) {
      return const SizedBox.shrink();
    }

    return AppCard(
      padding: const EdgeInsets.all(18),
      elevated: true,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        crossAxisAlignment: isArabic
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Text(
            'historical_information'.tr(),
            textDirection: textDirection,
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            information,
            textDirection: textDirection,
            textAlign: isArabic ? TextAlign.right : TextAlign.left,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
              height: 1.7,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNationalAddressCard() {
    final place = widget.place;

    if (place == null) {
      return const SizedBox.shrink();
    }

    final hasAnyNationalAddress = [
      place.nationalAddress,
      place.buildingNumber,
      place.district,
      place.city,
      place.postalCode,
      place.additionalNumber,
    ].any((value) => value.trim().isNotEmpty);

    if (!hasAnyNationalAddress) {
      return const SizedBox.shrink();
    }

    return AppCard(
      padding: const EdgeInsets.all(18),
      elevated: true,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        children: [
          _buildInfoRow(
            icon: Icons.home_work_outlined,
            title: 'national_address'.tr(),
            value: place.localizedNationalAddress(isArabic),
          ),
          if (place.buildingNumber.trim().isNotEmpty) ...[
            const Divider(height: 24),
            _buildInfoRow(
              icon: Icons.numbers_rounded,
              title: 'building_number'.tr(),
              value: place.buildingNumber,
            ),
          ],
          if (place.district.trim().isNotEmpty) ...[
            const Divider(height: 24),
            _buildInfoRow(
              icon: Icons.location_city_outlined,
              title: 'district'.tr(),
              value: place.localizedDistrict(isArabic),
            ),
          ],
          if (place.city.trim().isNotEmpty) ...[
            const Divider(height: 24),
            _buildInfoRow(
              icon: Icons.apartment_outlined,
              title: 'city'.tr(),
              value: place.localizedCity(isArabic),
            ),
          ],
          if (place.postalCode.trim().isNotEmpty) ...[
            const Divider(height: 24),
            _buildInfoRow(
              icon: Icons.local_post_office_outlined,
              title: 'postal_code'.tr(),
              value: place.postalCode,
            ),
          ],
          if (place.additionalNumber.trim().isNotEmpty) ...[
            const Divider(height: 24),
            _buildInfoRow(
              icon: Icons.tag_outlined,
              title: 'additional_number'.tr(),
              value: place.additionalNumber,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPeopleSection() {
    if (widget.place == null) {
      return const SizedBox.shrink();
    }

    return AppCard(
      padding: const EdgeInsets.all(18),
      elevated: true,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        crossAxisAlignment: isArabic
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Row(
            textDirection: textDirection,
            children: [
              const Icon(Icons.groups_2_outlined, color: AppColors.green),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'related_people'.tr(),
                  textDirection: textDirection,
                  textAlign: isArabic ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isLoadingPeople)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(color: AppColors.green),
              ),
            )
          else if (people.isEmpty)
            Text(
              peopleLoadFailed
                  ? 'people_load_error'.tr()
                  : 'people_not_available'.tr(),
              textDirection: textDirection,
              textAlign: isArabic ? TextAlign.right : TextAlign.left,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 14),
            )
          else
            ...people.asMap().entries.map((entry) {
              final index = entry.key;
              final person = entry.value;
              final role = person.localizedRole(isArabic).trim();
              final description = person.localizedDescription(isArabic).trim();

              return Column(
                crossAxisAlignment: isArabic
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (index > 0) const Divider(height: 26),
                  Text(
                    person.localizedName(isArabic),
                    textDirection: textDirection,
                    textAlign: isArabic ? TextAlign.right : TextAlign.left,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (role.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      role,
                      textDirection: textDirection,
                      textAlign: isArabic ? TextAlign.right : TextAlign.left,
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Text(
                      description,
                      textDirection: textDirection,
                      textAlign: isArabic ? TextAlign.right : TextAlign.left,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 14,
                        height: 1.6,
                      ),
                    ),
                  ],
                  if (person.sourceName.trim().isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Text(
                      '${'source'.tr()}: ${person.sourceName}',
                      textDirection: textDirection,
                      textAlign: isArabic ? TextAlign.right : TextAlign.left,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              );
            }),
        ],
      ),
    );
  }

  // =========================================================
  // الواجهة
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final hasGallery =
        widget.place != null &&
        widget.place!.images
            .where(
              (item) =>
                  item.trim().isNotEmpty && item.trim() != widget.displayImage,
            )
            .toSet()
            .isNotEmpty;

    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          centerTitle: true,
          title: Text(
            'place_details'.tr(),
            textDirection: textDirection,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          leading: AppIconButton(
            icon: isArabic
                ? Icons.arrow_forward_ios_rounded
                : Icons.arrow_back_ios_new_rounded,
            onPressed: () => Navigator.pop(context),
            backgroundColor: Colors.transparent,
            foregroundColor: AppColors.green,
          ),
          actions: [
            AppIconButton(
              icon: favorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              onPressed: toggleFavorite,
              backgroundColor: Colors.transparent,
              foregroundColor: AppColors.green,
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.displayImage.trim().isNotEmpty) ...[
                _buildMainImage().appEnter(),
                if (hasGallery) ...[
                  const SizedBox(height: 14),
                  _buildGallery().appEnter(
                    delay: const Duration(milliseconds: 60),
                  ),
                ],
                const SizedBox(height: 22),
              ],
              Text(
                translatedPlaceName,
                textDirection: textDirection,
                textAlign: isArabic ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                  color: AppColors.green,
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ).appEnter(delay: const Duration(milliseconds: 90)),
              const SizedBox(height: 10),
              Text(
                translatedDescription,
                textDirection: textDirection,
                textAlign: isArabic ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 15,
                  height: 1.7,
                ),
              ).appEnter(delay: const Duration(milliseconds: 120)),
              const SizedBox(height: 25),
              AppCard(
                padding: const EdgeInsets.all(18),
                elevated: true,
                borderRadius: BorderRadius.circular(20),
                child: Column(
                  children: [
                    _buildInfoRow(
                      icon: Icons.location_on_outlined,
                      title: 'location'.tr(),
                      value: widget.place != null
                          ? widget.place!.localizedAddress(isArabic)
                          : 'makkah_al_mukarramah'.tr(),
                    ),
                    const Divider(height: 25),
                    _buildInfoRow(
                      icon: Icons.info_outline_rounded,
                      title: 'category'.tr(),
                      value: translatedCategory,
                    ),
                    if (widget.place != null) ...[
                      const Divider(height: 25),
                      _buildInfoRow(
                        icon: Icons.star_rounded,
                        title: 'rating'.tr(),
                        value:
                            '${currentRating.toStringAsFixed(1)} / 5 ($currentReviewCount)',
                        forceValueLtr: true,
                      ),
                    ],
                    const Divider(height: 25),
                    _buildInfoRow(
                      icon: Icons.explore_outlined,
                      title: 'service'.tr(),
                      value: 'explore_landmark'.tr(),
                    ),
                  ],
                ),
              ).appEnter(delay: const Duration(milliseconds: 160)),
              if (widget.place != null) ...[
                const SizedBox(height: 20),
                _buildRatingSection().appEnter(
                  delay: const Duration(milliseconds: 175),
                ),
                const SizedBox(height: 20),
                _buildNationalAddressCard().appEnter(
                  delay: const Duration(milliseconds: 190),
                ),
              ],
              const SizedBox(height: 20),
              _buildHistoricalInfo().appEnter(
                delay: const Duration(milliseconds: 210),
              ),
              const SizedBox(height: 20),
              _buildPeopleSection().appEnter(
                delay: const Duration(milliseconds: 230),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 55,
                child: AppPrimaryButton(
                  label: 'view_on_map'.tr(),
                  icon: const Icon(Icons.map_outlined, color: Colors.white),
                  onPressed: widget.place == null
                      ? () {
                          ScaffoldMessenger.of(context).hideCurrentSnackBar();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'location_data_unavailable'.tr(),
                                textDirection: textDirection,
                              ),
                            ),
                          );
                        }
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  MapScreen(initialPlace: widget.place),
                            ),
                          );
                        },
                ),
              ).appEnter(delay: const Duration(milliseconds: 250)),
              const SizedBox(height: 25),
              ExternalContentSection(placeName: widget.displayName)
                  .appEnter(delay: const Duration(milliseconds: 280)),
              const SizedBox(height: 25),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String value,
    bool forceValueLtr = false,
  }) {
    return Row(
      textDirection: textDirection,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 45,
          height: 45,
          decoration: BoxDecoration(
            color: AppColors.goldSoft,
            borderRadius: BorderRadius.circular(13),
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
                title,
                textDirection: textDirection,
                textAlign: isArabic ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value.trim().isEmpty ? '-' : value,
                textDirection: forceValueLtr
                    ? ui.TextDirection.ltr
                    : textDirection,
                textAlign: forceValueLtr
                    ? (isArabic ? TextAlign.right : TextAlign.left)
                    : (isArabic ? TextAlign.right : TextAlign.left),
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
