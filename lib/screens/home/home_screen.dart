import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../adhkar/adhkar_screen.dart';
import '../camera/camera_screen.dart';
import '../map/map_screen.dart';
import '../place/places_screen.dart';
import '../profile/profile_screen.dart';

class HomeScreen extends StatefulWidget {
  final String visitorType;

  const HomeScreen({super.key, required this.visitorType});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const green = Color(0xFF287D5A);
  static const gold = Color(0xFFD8B45A);
  static const background = Color(0xFFF7F5EF);
  static const dark = Color(0xFF24221F);
  static const gray = Color(0xFF77716A);

  bool get isArabic => context.locale.languageCode == 'ar';

  ui.TextDirection get textDirection =>
      isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr;

  int _index = 1;

  final ScrollController _placesController = ScrollController();

  void _movePlaces(double amount) {
    if (!_placesController.hasClients) return;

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
    MapScreen(onBack: () => _goTo(1)),
  ];

  final List<_PlaceItem> _places = const [
    _PlaceItem(
      'masjid_haram',
      'masjid_haram_subtitle',
      'assets/images/places/masjid_haram.png',
    ),
    _PlaceItem(
      'ghaar_hiraa',
      'ghaar_hiraa_subtitle',
      'assets/images/places/ghaar_hiraa.png',
    ),
    _PlaceItem(
      'jabal_alnoor',
      'jabal_alnoor_subtitle',
      'assets/images/places/jabal_alnoor.png',
    ),
    _PlaceItem(
      'jabal_thawr',
      'jabal_thawr_subtitle',
      'assets/images/places/jabal_thawr.png',
    ),
  ];

  final List<_ExperienceItem> _experiences = const [
    _ExperienceItem(
      title: 'culture_history',
      subtitle: 'culture_history_subtitle',
      icon: Icons.account_balance_outlined,
    ),
    _ExperienceItem(
      title: 'makkah_cuisine',
      subtitle: 'makkah_cuisine_subtitle',
      icon: Icons.restaurant_outlined,
    ),
  ];

  void _goTo(int index) {
    setState(() => _index = index);
  }

  Widget get _home => SafeArea(
    bottom: false,
    child: CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: _header),
        SliverToBoxAdapter(child: _hero),
        SliverToBoxAdapter(child: _sectionTitle),
        SliverToBoxAdapter(child: _placesList),
        SliverToBoxAdapter(child: _experiencesSection),
        SliverToBoxAdapter(child: _cameraCard),
        SliverToBoxAdapter(child: _mapCard),
        SliverToBoxAdapter(child: _heritageSection),
        SliverToBoxAdapter(child: _footerText),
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
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  color: dark,
                ),
              ),
              Text(
                'MAKKAH TURA',
                textDirection: ui.TextDirection.ltr,
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 2,
                  color: Color(0xFF93897B),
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
                Image.asset(
                  'assets/images/places/masjid_haram.png',
                  fit: BoxFit.cover,
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: .72),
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
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 29,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        'hero_description'.tr(),
                        style: TextStyle(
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
    padding: EdgeInsets.fromLTRB(20, 28, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'discover_makkah'.tr(),
          style: TextStyle(
            color: dark,
            fontSize: 27,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: 5),
        Text(
          'discover_makkah_subtitle'.tr(),
          style: TextStyle(color: gray, fontSize: 13),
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
            return _placeCard(_places[index]);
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

  Widget _placeCard(_PlaceItem place) {
    return GestureDetector(
      onTap: () => _goTo(0),
      child: Container(
        width: 175,
        margin: const EdgeInsets.only(left: 12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22)),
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
                    Colors.black.withValues(alpha: .8),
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
                      color: Color(0xFFE5CE96),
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
    );
  }

  Widget get _experiencesSection => Padding(
    padding: const EdgeInsets.fromLTRB(20, 26, 20, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'home_experiences'.tr(),
          style: TextStyle(
            color: dark,
            fontSize: 27,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'home_experiences_subtitle'.tr(),
          style: TextStyle(color: gray, fontSize: 13),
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
            childAspectRatio: 1.20,
          ),
          itemBuilder: (_, index) {
            return _experienceCard(_experiences[index]);
          },
        ),
      ],
    ),
  );

  Widget _experienceCard(_ExperienceItem experience) {
    return GestureDetector(
      onTap: () {},
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: const Color(0xFFE7E0D5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 43,
              height: 43,
              decoration: BoxDecoration(
                color: gold.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(experience.icon, color: green, size: 23),
            ),
            const SizedBox(height: 10),
            Text(
              experience.title.tr(),
              style: const TextStyle(
                color: dark,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              experience.subtitle.tr(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: gray, fontSize: 10, height: 1.4),
            ),
            const SizedBox(height: 8),

            const Align(
              alignment: AlignmentDirectional.bottomEnd,
              child: Icon(Icons.arrow_back_rounded, color: green, size: 18),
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
    child: GestureDetector(
      onTap: () => _goTo(2),
      child: Container(
        height: 150,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFFEAE5D9),
          borderRadius: BorderRadius.circular(23),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              bottom: -15,
              child: Icon(
                Icons.map_outlined,
                size: 105,
                color: green.withValues(alpha: .12),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'explore_on_map'.tr(),
                  style: TextStyle(
                    color: dark,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'map_card_subtitle'.tr(),
                  style: TextStyle(color: gray, fontSize: 12),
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
                image: 'assets/images/places/masjid_haram.png',
                title: 'masjid_haram'.tr(),
                subtitle: 'heritage_masjid_subtitle'.tr(),
              ),

              _heritageCard(
                image: 'assets/images/places/ghaar_hiraa.png',
                title: 'ghaar_hiraa'.tr(),
                subtitle: 'heritage_hiraa_subtitle'.tr(),
              ),

              _heritageCard(
                image: 'assets/images/places/jabal_alnoor.png',
                title: 'jabal_alnoor'.tr(),
                subtitle: 'heritage_noor_subtitle'.tr(),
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
  }) {
    return Container(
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
                  style: const TextStyle(
                    color: Color(0xFFE5CE96),
                    fontSize: 10,
                  ),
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
    );
  }

  Widget get _footerText => Padding(
    padding: EdgeInsets.fromLTRB(30, 35, 30, 0),
    child: Column(
      children: [
        Text(
          'app_footer_title'.tr(),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: dark,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: 7),
        Text(
          'app_footer_subtitle'.tr(),
          textAlign: TextAlign.center,
          style: TextStyle(color: gray, fontSize: 12, height: 1.6),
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
          unselectedItemColor: const Color(0xFF99938A),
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
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE6E0D6)),
        ),
        child: Icon(icon, color: green, size: 22),
      ),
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

  static Widget _lightButton(String text, VoidCallback onTap) {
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
            const Icon(Icons.arrow_back_rounded, color: green, size: 17),
          ],
        ),
      ),
    );
  }

  static Widget _greenButton(String text) {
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
          const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 15),
        ],
      ),
    );
  }

  static Widget _carouselArrow({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .94),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .12),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Icon(icon, color: green, size: 24),
      ),
    );
  }

  static Widget _actionCard({
    required Color color,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(23),
        ),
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
            const Icon(Icons.arrow_back_rounded, color: Colors.white),
          ],
        ),
      ),
    );
  }
}

class _PlaceItem {
  final String title;
  final String subtitle;
  final String image;

  const _PlaceItem(this.title, this.subtitle, this.image);
}

class _ExperienceItem {
  final String title;
  final String subtitle;
  final IconData icon;

  const _ExperienceItem({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}
