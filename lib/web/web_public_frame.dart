import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/constants/app_constants.dart';
import '../core/router/route_names.dart';
import '../core/strings/app_strings.dart';
import '../core/theme/app_tokens.dart';
import '../features/auth/providers/auth_providers.dart';
import 'web_layout.dart';
import 'web_shell.dart';
import 'web_strings.dart';
import 'web_widgets.dart';

/// Visitors who haven't logged in, on the sports grounds and tournaments
/// everyone may see: a clean bar across the top, with those two and Log in
/// and Get started, over the page ([child]). [path] is where they are.
class WebPublicFrame extends StatelessWidget {
  final String path;
  final Widget child;

  const WebPublicFrame({super.key, required this.path, required this.child});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.palette.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TopBar(path: path),
          Expanded(child: WebShellScope(title: null, hasShortcuts: false, child: child)),
        ],
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  final String path;

  const _TopBar({required this.path});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;

    void logIn() {
      ref.read(chosenRoleProvider.notifier).state = null; // logging in, not signing up
      context.push(Routes.login);
    }

    // The website is the sports side: new accounts book grounds.
    void signUp() {
      ref.read(chosenRoleProvider.notifier).state = UserRole.player;
      context.push(Routes.login);
    }

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.line)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: p.isDark ? 0.3 : 0.03), blurRadius: 18, offset: const Offset(0, 4))],
      ),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: WebLayout.gridWidth + 2 * Space.xl),
        child: SizedBox(
          height: 72,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xl),
            child: Row(
              children: [
                WebLogo(size: 32, onTap: () => context.go(Routes.welcome)),
                const SizedBox(width: 32),
                _Link(
                  label: AppStrings.sportsGrounds,
                  selected: path.startsWith(Routes.grounds),
                  onTap: () => context.go(Routes.grounds),
                ),
                const SizedBox(width: 4),
                _Link(
                  label: AppStrings.tournaments,
                  selected: path.startsWith(Routes.tournaments),
                  onTap: () => context.go(Routes.tournaments),
                ),
                const Spacer(),
                TextButton(
                  style:
                      TextButton.styleFrom(foregroundColor: p.ink, padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: logIn,
                  child: const Text(AppStrings.logIn),
                ),
                const SizedBox(width: Space.xs),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                  onPressed: signUp,
                  child: const Text(WebStrings.getStarted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A place in the bar, underlined in the brand's orange when the visitor is there.
class _Link extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Link({required this.label, required this.selected, required this.onTap});

  @override
  State<_Link> createState() => _LinkState();
}

class _LinkState extends State<_Link> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      selected: widget.selected,
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              decoration: BoxDecoration(
                color: widget.selected
                    ? p.brandTint
                    : _hovered
                        ? p.surfaceSunken
                        : Colors.transparent,
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
              child: Text(
                widget.label,
                style: TextStyle(
                  color: widget.selected ? p.onBrandTint : (_hovered ? p.ink : p.inkSoft),
                  fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
