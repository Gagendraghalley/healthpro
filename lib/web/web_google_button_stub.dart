import 'package:flutter/widgets.dart';

/// The website's Google button (web_google_button_web.dart). Not on the
/// phones, which have Google's picker behind the app's own GoogleButton.
class WebGoogleButton extends StatelessWidget {
  final Future<void> ready;

  const WebGoogleButton({super.key, required this.ready});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
