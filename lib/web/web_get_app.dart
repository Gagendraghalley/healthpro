import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/config/env.dart';
import '../core/theme/app_tokens.dart';
import '../core/utils/launcher_utils.dart';
import 'web_strings.dart';

/// The phone apps' pages in the stores, which the website points to.
abstract final class AppStores {
  static const googlePlay = 'https://play.google.com/store/apps/details?id=bt.kuzuhelp.app';
  static const appStore = 'https://apps.apple.com/app/id6818068893';
}

/// The stores' own badges (web/badges, as Google and Apple give them, the
/// same height side by side), each opening the app's page in a new tab.
/// [onlyThisPhone]: in an Android phone's or an iPhone's browser, its own
/// store's alone; both elsewhere.
class StoreBadges extends StatelessWidget {
  final double height;
  final bool onlyThisPhone;
  final WrapAlignment alignment;

  const StoreBadges({super.key, this.height = 48, this.onlyThisPhone = false, this.alignment = WrapAlignment.start});

  @override
  Widget build(BuildContext context) {
    final platform = defaultTargetPlatform;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: alignment,
      children: [
        if (!onlyThisPhone || platform != TargetPlatform.iOS)
          _StoreBadge(
            image: 'badges/google-play.png',
            aspectRatio: 564 / 168,
            label: WebStrings.onGooglePlay,
            link: AppStores.googlePlay,
            height: height,
          ),
        if (!onlyThisPhone || platform != TargetPlatform.android)
          _StoreBadge(
            image: 'badges/app-store.png',
            aspectRatio: 479 / 160,
            label: WebStrings.onAppStore,
            link: AppStores.appStore,
            height: height,
          ),
      ],
    );
  }
}

/// One store's badge, lifting a little under the pointer. Its picture is
/// served by the website (web/badges), so the phone apps don't carry it;
/// if it can't be had, its words stand in, on the same black.
class _StoreBadge extends StatefulWidget {
  final String image;
  final double aspectRatio;
  final String label;
  final String link;
  final double height;

  const _StoreBadge({
    required this.image,
    required this.aspectRatio,
    required this.label,
    required this.link,
    required this.height,
  });

  @override
  State<_StoreBadge> createState() => _StoreBadgeState();
}

class _StoreBadgeState extends State<_StoreBadge> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final height = widget.height;
    final width = height * widget.aspectRatio;
    final radius = BorderRadius.circular(height * 0.2);
    return Semantics(
      link: true,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: () => LauncherUtils.openLink(widget.link),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: width,
            height: height,
            transform: Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: _hovered ? 0.22 : 0.10),
                  blurRadius: _hovered ? 18 : 8,
                  offset: Offset(0, _hovered ? 8 : 3),
                ),
              ],
            ),
            child: Image.network(
              widget.image,
              width: width,
              height: height,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              errorBuilder: (context, _, __) => Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.black, borderRadius: radius),
                child: Text(
                  widget.label,
                  style: TextStyle(color: Colors.white, fontSize: height * 0.26, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// In a phone's browser (the app's welcome screen, on the website): the
/// app, what it adds, the store badge for this phone, and that the account
/// is the same.
class WebGetAppCard extends StatelessWidget {
  const WebGetAppCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: Color.alphaBlend(p.brandTint.withValues(alpha: 0.55), p.surface),
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: p.brand.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(Radii.md)),
                child: Icon(Icons.phone_iphone_rounded, color: p.brand),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(WebStrings.getTheApp, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(WebStrings.getTheAppInfo, style: text.bodyMedium?.copyWith(color: p.inkSoft, height: 1.45)),
          const SizedBox(height: Space.md),
          const StoreBadges(height: 44, onlyThisPhone: true),
          const SizedBox(height: Space.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.key_rounded, size: 18, color: p.muted),
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Text(
                  WebStrings.sameAccountInfo(google: Env.googleOnWeb, apple: Env.appleOnWeb),
                  style: text.bodySmall?.copyWith(color: p.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
