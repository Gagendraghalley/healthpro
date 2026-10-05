import 'package:flutter/material.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart' show AppleLogoPainter;

import '../../../core/strings/app_strings.dart';

/// 'Continue with Apple' (A3, iPhones): black with Apple's logo, the size of
/// GoogleButton, as Apple's Human Interface Guidelines ask (never smaller than
/// another sign-in button); white in dark mode, as they also ask. Shows a
/// spinner while [isLoading].
class AppleButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool isLoading;

  const AppleButton({super.key, required this.onPressed, this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark ? Colors.white : Colors.black;
    final ink = dark ? Colors.black : Colors.white;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: ink,
        disabledBackgroundColor: fill.withValues(alpha: 0.6),
        disabledForegroundColor: ink,
      ),
      onPressed: isLoading ? null : onPressed,
      child: isLoading
          ? SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                strokeCap: StrokeCap.round,
                color: ink,
                semanticsLabel: AppStrings.continueWithApple,
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Apple's logo sits a little high in its box; nudged down to line up with the text.
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: SizedBox(
                    width: 16, // the logo's 25:31, as in the package's own button
                    height: 20,
                    child: CustomPaint(painter: AppleLogoPainter(color: ink)),
                  ),
                ),
                const SizedBox(width: 10),
                const Flexible(child: Text(AppStrings.continueWithApple, overflow: TextOverflow.ellipsis)),
              ],
            ),
    );
  }
}
