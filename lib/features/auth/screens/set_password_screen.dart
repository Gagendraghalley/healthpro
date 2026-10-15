import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/form_footer.dart';
import '../../../shared/widgets/primary_button.dart';
import '../providers/auth_providers.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/logout_button.dart';
import '../widgets/password_field.dart';

/// A5 Set password
/// Purpose: After confirming their email with a code, users choose the password
/// they log in with from then on. Also the last step of 'Forgot password?', and
/// 'Change password' in Settings (D1), where it goes back when saved.
/// Signing up and resetting show the brand's roof (AuthScaffold); changing it
/// from Settings is a plain page under the app bar, with Save at the foot.
/// Backend: Updates the auth user's password and marks it in user metadata.
/// Done when: The user can log out and log back in with email and password.
class SetPasswordScreen extends ConsumerStatefulWidget {
  const SetPasswordScreen({super.key});

  @override
  ConsumerState<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends ConsumerState<SetPasswordScreen> {
  static const _minLength = AppConstants.minPasswordLength;

  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  // Read once: saving clears the code request, and the title shouldn't change.
  late final bool _isReset = ref.read(otpRequestProvider)?.isPasswordReset ?? false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(authActionsProvider).setPassword(_password.text);
      if (!mounted) return;
      if (context.canPop()) {
        // Changed from Settings.
        final messenger = ScaffoldMessenger.of(context);
        context.pop();
        messenger.showSnackBar(const SnackBar(content: Text(AppStrings.passwordChanged)));
      } else {
        context.go(Routes.splash); // on to the user's first screen
      }
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The two password boxes and any error; [changing], from Settings;
  /// [sideBySide], in a wide window.
  Widget _fields({required bool changing, bool sideBySide = false}) {
    final error = _error;
    final password = PasswordField(
      controller: _password,
      label: changing ? AppStrings.newPassword : AppStrings.password,
      required: changing,
      helperText: AppStrings.passwordHint(_minLength),
      autofillHints: const [AutofillHints.newPassword],
      textInputAction: TextInputAction.next,
      validator: (v) => (v ?? '').length < _minLength ? AppStrings.passwordTooShort(_minLength) : null,
    );
    final confirm = PasswordField(
      controller: _confirm,
      label: changing ? AppStrings.confirmNewPassword : AppStrings.confirmPassword,
      required: changing,
      autofillHints: const [AutofillHints.newPassword],
      textInputAction: TextInputAction.done,
      validator: (v) => v == _password.text ? null : AppStrings.passwordsDontMatch,
      onFieldSubmitted: (_) => _save(),
    );
    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (sideBySide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: password),
                  const SizedBox(width: Space.md),
                  Expanded(child: confirm),
                ],
              )
            else ...[
              password,
              const SizedBox(height: Space.md),
              confirm,
            ],
            if (error != null) ...[
              const SizedBox(height: Space.md),
              FormError(error),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final changing = context.canPop();
    final save = PrimaryButton(label: AppStrings.savePassword, isLoading: _saving, onPressed: _save);

    if (changing) {
      final hint = Text(
        AppStrings.changePasswordHint,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.palette.muted),
      );
      final checks = _PasswordChecks(password: _password, confirm: _confirm, minLength: _minLength);
      return Scaffold(
        appBar: AppBar(title: const Text(AppStrings.changePassword)),
        // The footer keeps clear of the home indicator itself.
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Wide (a browser): the boxes side by side on a card,
                    // beside what makes a strong password; narrow, one column.
                    if (constraints.maxWidth >= 900) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.all(Space.lg),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(Space.xl),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      hint,
                                      const SizedBox(height: Space.xl),
                                      _fields(changing: true, sideBySide: true),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: Space.xl),
                            SizedBox(width: 360, child: checks),
                          ],
                        ),
                      );
                    }
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.xl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          hint,
                          const SizedBox(height: Space.xl),
                          _fields(changing: true),
                          const SizedBox(height: Space.lg),
                          checks,
                        ],
                      ),
                    );
                  },
                ),
              ),
              FormFooter.button(save),
            ],
          ),
        ),
      );
    }

    return AuthScaffold(
      icon: Icons.lock_outline_rounded,
      title: _isReset ? AppStrings.newPasswordTitle : AppStrings.createPasswordTitle,
      subtitle: AppStrings.createPasswordHint,
      // No back button during sign-up: the user is logged in, and a password comes first.
      showBack: false,
      actions: const [LogoutButton()],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _fields(changing: false),
          const SizedBox(height: 28),
          save,
        ],
      ),
    );
  }
}

/// What makes a strong password, ticked off as it's typed: long enough and
/// the two boxes matching (what Save checks), a mix of letters, numbers and
/// a symbol (advice), and a tip not to reuse one.
class _PasswordChecks extends StatelessWidget {
  final TextEditingController password;
  final TextEditingController confirm;
  final int minLength;

  const _PasswordChecks({required this.password, required this.confirm, required this.minLength});

  static final _letter = RegExp('[A-Za-z]');
  static final _digit = RegExp('[0-9]');
  static final _symbol = RegExp(r'[^A-Za-z0-9\s]');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ok = p.status(StatusTone.approved).foreground;
    Widget check(bool met, String label) => Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: Row(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  met ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  key: ValueKey(met),
                  size: 20,
                  color: met ? ok : p.muted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: met ? p.ink : p.inkSoft, fontWeight: met ? FontWeight.w600 : FontWeight.w500),
                ),
              ),
            ],
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: ListenableBuilder(
          listenable: Listenable.merge([password, confirm]),
          builder: (context, _) {
            final text = password.text;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppStrings.strongPassword,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: Space.md),
                check(text.length >= minLength, AppStrings.passwordCheckLength(minLength)),
                check(text.isNotEmpty && confirm.text == text, AppStrings.passwordCheckMatch),
                check(
                  _letter.hasMatch(text) && _digit.hasMatch(text) && _symbol.hasMatch(text),
                  AppStrings.passwordTipMix,
                ),
                Row(
                  children: [
                    Icon(Icons.lightbulb_outline_rounded, size: 20, color: p.brand),
                    const SizedBox(width: 10),
                    Expanded(child: Text(AppStrings.passwordTipOwn, style: TextStyle(color: p.inkSoft))),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
