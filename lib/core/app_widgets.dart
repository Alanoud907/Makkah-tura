// ============================================================================
// الملف: app_widgets.dart
// الوظيفة: مكونات واجهة مشتركة قابلة لإعادة الاستخدام.
// الأقسام/المسؤوليات الرئيسية:
// - البطاقات والأزرار
// - حقول الإدخال والصور
// - الحالات الفارغة والتحميل والروابط
// ============================================================================
import 'package:animations/animations.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_theme.dart';

class AppPagePadding extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const AppPagePadding({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.xl,
      AppSpacing.lg,
      AppSpacing.xl,
      AppSpacing.section,
    ),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(padding: padding, child: child);
  }
}

class AppSectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final String actionLabel;

  const AppSectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.onTap,
    this.actionLabel = 'عرض الكل',
  });

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        if (subtitle != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );

    if (onTap == null) {
      return content;
    }

    return Row(
      children: [
        Expanded(child: content),
        TextButton(onPressed: onTap, child: Text(actionLabel)),
      ],
    );
  }
}

// ===============================================================
// Card with press animation
// ===============================================================

class AppCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final BorderRadius borderRadius;
  final bool elevated;
  final bool expandWidth;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.onTap,
    this.backgroundColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.lg)),
    this.elevated = false,
    this.expandWidth = true,
  });

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!mounted || widget.onTap == null) {
      return;
    }

    if (_pressed == value) {
      return;
    }

    setState(() {
      _pressed = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: widget.expandWidth ? double.infinity : null,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? AppColors.surface,
        borderRadius: widget.borderRadius,
        border: Border.all(color: AppColors.border),
        boxShadow: widget.elevated
            ? [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: _pressed ? 0.035 : 0.05,
                  ),
                  blurRadius: _pressed ? 12 : 18,
                  offset: Offset(0, _pressed ? 5 : 8),
                ),
              ]
            : null,
      ),
      child: widget.child,
    );

    final animatedCard = AnimatedScale(
      scale: _pressed ? 0.985 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: card,
    );

    if (widget.onTap == null) {
      return animatedCard;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: widget.onTap,
      child: animatedCard,
    );
  }
}

// ===============================================================
// Pill
// ===============================================================

class AppPill extends StatelessWidget {
  final String label;
  final Widget? leading;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const AppPill({
    super.key,
    required this.label,
    this.leading,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.goldSoft,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: foregroundColor ?? AppColors.green),
          ),
        ],
      ),
    );
  }
}

// ===============================================================
// Primary Button
// ===============================================================

class AppPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final bool loading;

  const AppPrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final content = AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: loading
          ? Row(
              key: const ValueKey('loading'),
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                _spinner,
                const SizedBox(width: 10),
                Flexible(child: Text(label)),
              ],
            )
          : Row(
              key: const ValueKey('content'),
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[icon!, const SizedBox(width: 8)],
                Flexible(child: Text(label)),
              ],
            ),
    );

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        child: content,
      ),
    );
  }

  Widget get _spinner {
    return const SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
    );
  }
}

// ===============================================================
// Outline Button
// ===============================================================

class AppOutlineButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;

  const AppOutlineButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final button = icon == null
        ? OutlinedButton(onPressed: onPressed, child: Text(label))
        : OutlinedButton.icon(
            onPressed: onPressed,
            icon: icon!,
            label: Text(label),
          );

    return SizedBox(width: double.infinity, child: button);
  }
}

// ===============================================================
// Icon Button with press animation
// ===============================================================

class AppIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const AppIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  State<AppIconButton> createState() => _AppIconButtonState();
}

class _AppIconButtonState extends State<AppIconButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!mounted || widget.onPressed == null) {
      return;
    }

    if (_pressed == value) {
      return;
    }

    setState(() {
      _pressed = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: widget.onPressed,
      child: AnimatedScale(
        scale: _pressed ? 0.91 : 1,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: widget.backgroundColor ?? AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(
            widget.icon,
            color: widget.foregroundColor ?? AppColors.green,
          ),
        ),
      ),
    );

    if (widget.tooltip == null || widget.tooltip!.isEmpty) {
      return button;
    }

    return Tooltip(message: widget.tooltip!, preferBelow: false, child: button);
  }
}

// ===============================================================
// Text Field
// ===============================================================

class AppTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String label;
  final String? hint;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;
  final bool obscureText;
  final ValueChanged<String>? onChanged;
  final TextAlign? textAlign;
  final TextDirection? textDirection;

  const AppTextField({
    super.key,
    this.controller,
    required this.label,
    this.hint,
    this.prefixIcon,
    this.suffixIcon,
    this.keyboardType,
    this.obscureText = false,
    this.onChanged,
    this.textAlign,
    this.textDirection,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      onChanged: onChanged,
      textAlign: textAlign ?? TextAlign.start,
      textDirection: textDirection,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: prefixIcon == null
            ? null
            : Icon(prefixIcon, color: AppColors.green),
        suffixIcon: suffixIcon,
      ),
    );
  }
}

// ===============================================================
// Network Image
// ===============================================================

class AppNetworkImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final Widget? placeholder;

  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.lg)),
    this.placeholder,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: CachedNetworkImage(
        imageUrl: url,
        width: width,
        height: height,
        fit: fit,
        fadeInDuration: const Duration(milliseconds: 250),
        placeholderFadeInDuration: const Duration(milliseconds: 120),
        placeholder: (context, _) {
          return placeholder ??
              const ColoredBox(
                color: AppColors.greenSoft,
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.green),
                ),
              );
        },
        errorWidget: (context, _, _) {
          return const ColoredBox(
            color: AppColors.goldSoft,
            child: Center(
              child: Icon(
                Icons.image_not_supported_outlined,
                color: AppColors.textSecondary,
              ),
            ),
          );
        },
      ),
    );
  }
}

// ===============================================================
// SVG Asset
// ===============================================================

class AppSvgAsset extends StatelessWidget {
  final String assetName;
  final double? width;
  final double? height;
  final ColorFilter? colorFilter;

  const AppSvgAsset({
    super.key,
    required this.assetName,
    this.width,
    this.height,
    this.colorFilter,
  });

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      assetName,
      width: width,
      height: height,
      colorFilter: colorFilter,
    );
  }
}

// ===============================================================
// Skeleton
// ===============================================================

class AppSkeleton extends StatelessWidget {
  final bool enabled;
  final Widget child;

  const AppSkeleton({super.key, required this.enabled, required this.child});

  @override
  Widget build(BuildContext context) {
    return Skeletonizer(enabled: enabled, child: child);
  }
}

// ===============================================================
// Animated Switcher
// ===============================================================

class AppAnimatedSwitcher extends StatelessWidget {
  final Widget child;

  const AppAnimatedSwitcher({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return PageTransitionSwitcher(
      duration: const Duration(milliseconds: 280),
      transitionBuilder: (child, primaryAnimation, secondaryAnimation) {
        return FadeThroughTransition(
          animation: primaryAnimation,
          secondaryAnimation: secondaryAnimation,
          child: child,
        );
      },
      child: child,
    );
  }
}

// ===============================================================
// Empty State
// ===============================================================

class AppEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
                  width: 88,
                  height: 88,
                  decoration: const BoxDecoration(
                    color: AppColors.goldSoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: AppColors.green, size: 42),
                )
                .animate()
                .scale(
                  begin: const Offset(.92, .92),
                  end: const Offset(1, 1),
                  duration: 320.ms,
                  curve: Curves.easeOutBack,
                )
                .fadeIn(duration: 220.ms),

            const SizedBox(height: AppSpacing.lg),

            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ).animate().fadeIn(duration: 220.ms),

            if (subtitle != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: AppColors.textSecondary),
              ).animate().fadeIn(delay: 80.ms, duration: 220.ms),
            ],

            if (action != null) ...[
              const SizedBox(height: AppSpacing.lg),
              action!.animate().fadeIn(delay: 120.ms, duration: 240.ms),
            ],
          ],
        ),
      ),
    );
  }
}

// ===============================================================
// Action Tile
// ===============================================================

class AppActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? iconBackground;

  const AppActionTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.iconBackground,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: iconBackground ?? AppColors.greenSoft,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(icon, color: AppColors.green),
          ),

          const SizedBox(width: AppSpacing.md),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),

                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
          ),

          if (onTap != null)
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 16,
              color: AppColors.textMuted,
            ),
        ],
      ),
    );
  }
}

// ===============================================================
// Standard Entrance Animation
// ===============================================================

extension AppAnimateExtension on Widget {
  Widget appEnter({Duration delay = Duration.zero}) {
    return animate(delay: delay)
        .fadeIn(duration: 320.ms)
        .slideY(
          begin: 0.04,
          end: 0,
          duration: 320.ms,
          curve: Curves.easeOutCubic,
        );
  }
}

// ===============================================================
// External Link Button
// ===============================================================

class AppLinkButton extends StatelessWidget {
  final String label;
  final Uri uri;
  final IconData icon;

  const AppLinkButton({
    super.key,
    required this.label,
    required this.uri,
    this.icon = Icons.open_in_new_rounded,
  });

  Future<void> _open(BuildContext context) async {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر فتح الرابط')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => _open(context),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
