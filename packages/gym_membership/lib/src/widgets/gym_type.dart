import 'package:flutter/material.dart';
import 'package:health_pro_core/health_pro_core.dart';

/// The platform's typeface (health_pro_core's brandFont), which the theme
/// already gives every page; kept for the Welcome page and the card picture.
const gymFont = brandFont;

/// [child] as it is: both themes (AppTheme, WelcomeTheme) already set the
/// platform's typefaces, Inter Display headings included, which putting one
/// font on every style here would undo. Kept so callers keep working.
class GymType extends StatelessWidget {
  final Widget child;

  const GymType({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;
}
