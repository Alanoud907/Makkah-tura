// ============================================================================
// الملف: home_screen.dart
// الوظيفة: الصفحة الرئيسية ومداخل أقسام التطبيق.
// الأقسام/المسؤوليات الرئيسية:
// - Header وHero
// - استكشاف المعالم
// - التجارب
// - الكاميرا والخريطة والتراث
// - Bottom Navigation
// ============================================================================
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/app_widgets.dart';
import '../../models/place_model.dart';

import '../camera/camera_screen.dart';
import '../map/map_screen.dart';
import '../place/places_screen.dart';
import '../place/place_details_screen.dart';
import '../profile/profile_screen.dart';
import '../adhkar/adhkar_screen.dart';
import '../heritage/heritage_screen.dart';
import '../../services/places_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const green = AppColors.green;
  static const gold = AppColors.gold;
  static const background = AppColors.background;
  static const dark = AppColors.text;
  static const gray = AppColors.textSecondary;

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  int _index = 1;

  final ScrollController _placesController = ScrollController();

  void _movePlaces(double amount) {
    if (!_placesController.hasClients) {
      return;
    }

    final position = _placesController.position;

    final target = (_placesController.offset + amount).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );

    _placesController.animateTo(
      target.toDouble(),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  List<Widget> get _pages => [
    PlacesScreen(onBack: () => _goTo(1)),
    _home,
    const ProfileScreen(showBackButton: false),
    MapScreen(onBack: () => _goTo(1)),
  ];
  final List<_PlaceItem> _places = [
    _PlaceItem(
      title: 'masjid_haram',
      subtitle: 'masjid_haram_subtitle',
      image: 'assets/images/places/masjid_haram.png',
      identityAliases: featuredPlaceAliases['masjid_haram']!,
    ),
    _PlaceItem(
      title: 'ghaar_hiraa',
      subtitle: 'ghaar_hiraa_subtitle',
      image: 'assets/images/places/ghaar_hiraa.png',
      identityAliases: featuredPlaceAliases['ghaar_hiraa']!,
    ),
    _PlaceItem(
      title: 'jabal_alnoor',
      subtitle: 'jabal_alnoor_subtitle',
      image: 'assets/images/places/jabal_alnoor.png',
      identityAliases: featuredPlaceAliases['jabal_alnoor']!,
    ),
    _PlaceItem(
      title: 'jabal_thawr',
      subtitle: 'jabal_thawr_subtitle',
      image: 'assets/images/places/jabal_thawr.png',
      identityAliases: featuredPlaceAliases['jabal_thawr']!,
    ),
  ];

  final List<_ExperienceItem> _experiences = const [
    _ExperienceItem(
      title: 'culture_history',
      subtitle: 'culture_history_subtitle',
      icon: Icons.account_balance_outlined,
      image: 'assets/images/home/home_2.png',
    ),
    _ExperienceItem(
      title: 'makkah_cuisine',
      subtitle: 'makkah_cuisine_subtitle',
      icon: Icons.restaurant_outlined,
      image: 'assets/images/home/home_3.png',
    ),
  ];

  void _goTo(int index) {
    if (_index == index) {
      return;
    }

    setState(() {
      _index = index;
    });
  }

  // بطاقات المعالم في الرئيسية تفتح المعلم نفسه مباشرة بدل فتح قائمة المعالم.
  Future<void> _openPlaceDetails(_PlaceItem item) async {
    try {
      final places = await PlacesService.getPlaces();
      final place = findFeaturedPlace(places, item.identityAliases);

      if (!mounted) return;
      if (place == null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('no_results'.tr())));
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PlaceDetailsScreen(place: place)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('places_load_error'.tr())));
    }
  }

  Widget get _home => SafeArea(
    bottom: false,
    child: CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: _header.appEnter()),
        SliverToBoxAdapter(
          child: _hero.appEnter(delay: const Duration(milliseconds: 60)),
        ),
        SliverToBoxAdapter(
          child: _sectionTitle.appEnter(
            delay: const Duration(milliseconds: 100),
          ),
        ),
        SliverToBoxAdapter(
          child: _placesList.appEnter(delay: const Duration(milliseconds: 140)),
        ),
        SliverToBoxAdapter(
          child: _experiencesSection.appEnter(
            delay: const Duration(milliseconds: 180),
          ),
        ),
        SliverToBoxAdapter(
          child: _cameraCard.appEnter(delay: const Duration(milliseconds: 220)),
        ),
        SliverToBoxAdapter(
          child: _mapCard.appEnter(delay: const Duration(milliseconds: 260)),
        ),
        SliverToBoxAdapter(
          child: _heritageSection.appEnter(
            delay: const Duration(milliseconds: 300),
          ),
        ),
        SliverToBoxAdapter(
          child: _footerText.appEnter(delay: const Duration(milliseconds: 340)),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 35)),
      ],
    ),
  );

  Widget get _header => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'app_name'.tr(),
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  color: dark,
                ),
              ),
              const Text(
                'MAKKAH TURA',
                textDirection: ui.TextDirection.ltr,
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 2,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _iconButton(Icons.auto_awesome_rounded, () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdhkarScreen()),
              );
            }),
            const SizedBox(width: 8),
            _iconButton(Icons.person_outline_rounded, () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              );
            }),
          ],
        ),
      ],
    ),
  );

  Widget get _hero => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final heroHeight = (constraints.maxWidth * 0.72)
            .clamp(360.0, 470.0)
            .toDouble();

        return SizedBox(
          height: heroHeight,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset('assets/images/home/home_1.png', fit: BoxFit.cover),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.72),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 22,
                  left: 22,
                  bottom: 22,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _tag('journey_starts_here'.tr()),
                      const SizedBox(height: 12),
                      Text(
                        'hero_title'.tr(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 29,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        'hero_description'.tr(),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _lightButton('explore_landmarks'.tr(), () => _goTo(0)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget get _sectionTitle => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'discover_makkah'.tr(),
          style: const TextStyle(
            color: dark,
            fontSize: 27,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'discover_makkah_subtitle'.tr(),
          style: const TextStyle(color: gray, fontSize: 13),
        ),
      ],
    ),
  );

  Widget get _placesList => SizedBox(
    height: 245,
    child: Stack(
      children: [
        ListView.builder(
          controller: _placesController,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          scrollDirection: Axis.horizontal,
          reverse: isArabic,
          physics: const BouncingScrollPhysics(),
          itemCount: _places.length,
          itemBuilder: (_, index) {
            return _placeCard(_places[index], index);
          },
        ),
        Positioned(
          right: 8,
          top: 95,
          child: _carouselArrow(
            icon: Icons.chevron_right_rounded,
            onTap: () => _movePlaces(190),
          ),
        ),
        Positioned(
          left: 8,
          top: 95,
          child: _carouselArrow(
            icon: Icons.chevron_left_rounded,
            onTap: () => _movePlaces(-190),
          ),
        ),
      ],
    ),
  );

  Widget _placeCard(_PlaceItem place, int index) {
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: SizedBox(
        width: 175,
        child: AppCard(
          onTap: () => _openPlaceDetails(place),
          padding: EdgeInsets.zero,
          elevated: true,
          borderRadius: BorderRadius.circular(22),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(place.image, fit: BoxFit.cover),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.8),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 15,
                  bottom: 15,
                  left: 15,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place.subtitle.tr(),
                        style: const TextStyle(
                          color: AppColors.gold,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        place.title.tr(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).appEnter(delay: Duration(milliseconds: index * 45));
  }

  Widget get _experiencesSection => Padding(
    padding: const EdgeInsets.fromLTRB(20, 26, 20, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'home_experiences'.tr(),
          style: const TextStyle(
            color: dark,
            fontSize: 27,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'home_experiences_subtitle'.tr(),
          style: const TextStyle(color: gray, fontSize: 13),
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _experiences.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.84,
          ),
          itemBuilder: (_, index) {
            return _experienceCard(_experiences[index]);
          },
        ),
      ],
    ),
  );

  Widget _experienceCard(_ExperienceItem experience) {
    return AppCard(
      padding: EdgeInsets.zero,
      elevated: true,
      borderRadius: BorderRadius.circular(21),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(experience.image, fit: BoxFit.cover),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.78),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      color: gold.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(experience.icon, color: dark, size: 23),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    experience.title.tr(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    experience.subtitle.tr(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.bottomEnd,
                    child: Icon(
                      isArabic
                          ? Icons.arrow_back_rounded
                          : Icons.arrow_forward_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget get _cameraCard => Padding(
    padding: const EdgeInsets.fromLTRB(20, 25, 20, 14),
    child: _actionCard(
      color: green,
      icon: Icons.camera_alt_outlined,
      title: 'recognize_what_you_see'.tr(),
      subtitle: 'recognize_what_you_see_subtitle'.tr(),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CameraScreen()),
        );
      },
    ),
  );

  Widget get _mapCard => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: AppCard(
      onTap: () => _goTo(3),
      padding: const EdgeInsets.all(20),
      elevated: true,
      borderRadius: BorderRadius.circular(23),
      backgroundColor: AppColors.border,
      child: SizedBox(
        height: 110,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              bottom: -15,
              child: Icon(
                Icons.map_outlined,
                size: 105,
                color: green.withValues(alpha: 0.12),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'explore_on_map'.tr(),
                  style: const TextStyle(
                    color: dark,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'map_card_subtitle'.tr(),
                  style: const TextStyle(color: gray, fontSize: 12),
                ),
                const SizedBox(height: 13),
                _greenButton('open_map'.tr()),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget get _heritageSection => Padding(
    padding: const EdgeInsets.fromLTRB(20, 30, 20, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'heritage_archive'.tr(),
          style: TextStyle(
            color: dark,
            fontSize: 27,
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 5),

        Text(
          'heritage_archive_subtitle'.tr(),
          style: TextStyle(color: gray, fontSize: 13),
        ),

        const SizedBox(height: 16),

        SizedBox(
          height: 190,
          child: ListView(
            scrollDirection: Axis.horizontal,
            reverse: isArabic,
            physics: const BouncingScrollPhysics(),
            children: [
              _heritageCard(
                image: 'assets/images/home/home_1.png',
                title: 'masjid_haram'.tr(),
                subtitle: 'heritage_masjid_subtitle'.tr(),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const HeritageScreen()),
                  );
                },
              ),

              _heritageCard(
                image: 'assets/images/home/home_2.png',
                title: 'heritage_crafts'.tr(),
                subtitle: 'heritage_crafts_subtitle'.tr(),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const HeritageScreen()),
                  );
                },
              ),

              _heritageCard(
                image: 'assets/images/home/home_4.png',
                title: 'heritage_memory'.tr(),
                subtitle: 'heritage_memory_subtitle'.tr(),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const HeritageScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _heritageCard({
    required String image,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 190,
        margin: const EdgeInsets.only(left: 12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(image, fit: BoxFit.cover),

            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: .78),
                  ],
                ),
              ),
            ),

            Positioned(
              right: 15,
              left: 15,
              bottom: 15,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subtitle,
                    style: const TextStyle(color: AppColors.gold, fontSize: 10),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget get _footerText => Padding(
    padding: const EdgeInsets.fromLTRB(30, 35, 30, 0),
    child: Column(
      children: [
        Text(
          'app_footer_title'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: dark,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          'app_footer_subtitle'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(color: gray, fontSize: 12, height: 1.6),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: textDirection,
      child: Scaffold(
        backgroundColor: background,
        body: IndexedStack(index: _index, children: _pages),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _index,
          onTap: _goTo,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: green,
          unselectedItemColor: AppColors.textMuted,
          elevation: 8,
          items: [
            BottomNavigationBarItem(
              icon: const Icon(Icons.explore_outlined),
              activeIcon: const Icon(Icons.explore_rounded),
              label: 'explore'.tr(),
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.home_outlined),
              activeIcon: const Icon(Icons.home_rounded),
              label: 'home'.tr(),
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.person_outline_rounded),
              activeIcon: const Icon(Icons.person_rounded),
              label: 'my_account'.tr(),
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.map_outlined),
              activeIcon: const Icon(Icons.map_rounded),
              label: 'map'.tr(),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _iconButton(IconData icon, VoidCallback onTap) {
    return AppIconButton(
      icon: icon,
      onPressed: onTap,
      backgroundColor: Colors.white,
      foregroundColor: green,
    );
  }

  static Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: gold,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: dark,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _lightButton(String text, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: const TextStyle(
                color: dark,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 7),
            Icon(
              isArabic ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
              color: green,
              size: 17,
            ),
          ],
        ),
      ),
    );
  }

  Widget _greenButton(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      decoration: BoxDecoration(
        color: green,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 5),
          Icon(
            isArabic ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
            color: Colors.white,
            size: 15,
          ),
        ],
      ),
    );
  }

  static Widget _carouselArrow({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return AppIconButton(
      icon: icon,
      onPressed: onTap,
      backgroundColor: Colors.white.withValues(alpha: 0.94),
      foregroundColor: green,
    );
  }

  Widget _actionCard({
    required Color color,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      elevated: true,
      backgroundColor: color,
      borderRadius: BorderRadius.circular(23),
      child: Row(
        children: [
          Container(
            width: 55,
            height: 55,
            decoration: BoxDecoration(
              color: gold,
              borderRadius: BorderRadius.circular(17),
            ),
            child: Icon(icon, color: dark, size: 27),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            isArabic ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
            color: Colors.white,
          ),
        ],
      ),
    );
  }
}

class _PlaceItem {
  final String title;
  final String subtitle;
  final String image;
  final Set<String> identityAliases;

  const _PlaceItem({
    required this.title,
    required this.subtitle,
    required this.image,
    required this.identityAliases,
  });
}

const Map<String, Set<String>> featuredPlaceAliases = {
  'masjid_haram': {'المسجد الحرام', 'Masjid al-Haram'},
  'ghaar_hiraa': {'غار حراء', 'Hira Cave'},
  'jabal_alnoor': {'جبل النور', 'Jabal Al-Nour'},
  'jabal_thawr': {'جبل ثور', 'Jabal Thawr'},
};

Place? findFeaturedPlace(Iterable<Place> places, Iterable<String> aliases) {
  final expected = aliases.map(_normalizePlaceIdentity).toSet();

  for (final place in places) {
    final names = <String>{
      _normalizePlaceIdentity(place.name),
      _normalizePlaceIdentity(place.nameEn),
    };
    if (names.any(expected.contains)) {
      return place;
    }
  }
  return null;
}

String _normalizePlaceIdentity(String value) {
  return value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class _ExperienceItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final String image;

  const _ExperienceItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.image,
  });
}
