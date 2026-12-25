import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../legal/legal_pages.dart';
import '../module/module_providers.dart';
import '../module/health_pro_module.dart';
import '../profiles/profile_repository.dart';
import '../router/core_routes.dart';
import '../theme/brand.dart';
import '../utils/friendly_error.dart';
import '../utils/validators.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/logo.dart';
import '../widgets/motion.dart';
import '../widgets/splash.dart';
import 'auth_layout.dart';
import 'install_app_button.dart';
import 'auth_repository.dart';
import 'sign_in_return.dart';

/// Why a code was emailed, which decides where entering it leads.
enum CodePurpose { signUp, signIn, resetCode }

/// The email a code went to, between asking for it and entering it.
class PendingCode {
  final String email;
  final CodePurpose purpose;
  final String? next;

  const PendingCode({required this.email, required this.purpose, this.next});

  /// New accounts and resets choose their 6-digit sign-in code next.
  bool get choosesCode => purpose != CodePurpose.signIn;
}

final pendingCodeProvider = StateProvider<PendingCode?>((ref) => null);

/// For visitors: the lead module's own Welcome (HealthProModule.buildWelcome)
/// or, without one, what Health Pro has (each module's public pages), and
/// signing up or in.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(enabledModulesProvider);
    // The splash while the modules load, rather than flashing the plain page
    // before a module's own. Only the page builds itself up (PageReveal): the
    // splash carries on from the web page's own at once, never swept in again.
    return SplashGate(
      ready: enabled.hasValue || !enabled.isLoading,
      builder: (context) => PageReveal(child: _page(context, enabled.valueOrNull ?? const <HealthProModule>[])),
    );
  }

  Widget _page(BuildContext context, List<HealthProModule> modules) {
    for (final m in modules) {
      final page = m.buildWelcome(context);
      if (page != null) return page;
    }
    // Health Pro's own, without Ask AI: none on the public pages.
    return _plainWelcome(context, modules);
  }

  Widget _plainWelcome(BuildContext context, List<HealthProModule> modules) {
    return AppPage(
      body: ListView(
        padding: pagePadding(context, horizontal: 20),
        children: [
          const Center(child: HealthProLogo(height: 150)),
          const SizedBox(height: 4),
          Text(
            'Services across Bhutan, with one account.',
            textAlign: TextAlign.center,
            style: context.text.titleMedium?.copyWith(color: context.brand.muted, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          for (final m in modules)
            for (final item in m.playerMenuItems().where((i) => i.isExternal || m.publicPaths.contains(i.route)))
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: MenuTile(
                  icon: item.icon,
                  title: item.title,
                  subtitle: item.subtitle,
                  trailing: item.isExternal ? const Icon(Icons.open_in_new_rounded, size: 20) : null,
                  onTap: () => item.open(context),
                ),
              ),
          const SizedBox(height: 28),
          FilledButton(onPressed: () => context.push(CoreRoutes.signUp), child: const Text('Sign up')),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => context.push(CoreRoutes.signIn), child: const Text('Sign in')),
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: () => context.push(CoreRoutes.registerVenue),
            icon: const Icon(Icons.storefront_rounded),
            label: const Text('Register your organisation'),
          ),
        ],
      ),
    );
  }
}

class SignInScreen extends ConsumerStatefulWidget {
  final String? next;

  const SignInScreen({super.key, this.next});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> with _GoogleReturns {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _boxes = GlobalKey<CodeBoxesState>();
  bool _busy = false;
  // Shown at first, so the dial shows each digit; the eye hides it.
  bool _hide = false;
  String? _error;

  /// All six digits are in: Sign in is only live then.
  bool get _codeComplete => Validators.signInCode(_code.text) == null;

  @override
  void initState() {
    super.initState();
    _code.addListener(_codeChanged);
    // Back from Google unfinished (turned off, cancelled): say why.
    _error = SignInReturn.take();
    listenForGoogleReturns((message) => setState(() => _error = message));
  }

  void _codeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _code.removeListener(_codeChanged);
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    final auth = ref.read(authRepositoryProvider);
    Future<void> signIn() => auth.signIn(email: _email.text, code: _code.text);
    await _run(() async {
      // Checked on the code's card: Login successful over the page as they go in.
      final boxes = _boxes.currentState;
      await (boxes == null
          ? signIn()
          : boxes.check(signIn, title: 'Login successful', message: 'Welcome back. Taking you in…'));
      if (mounted) context.go(widget.next ?? CoreRoutes.home);
    });
  }

  /// Emails a code: to sign in without their own code, or to choose a new
  /// one.
  Future<void> _sendCode(CodePurpose purpose) async {
    if (Validators.email(_email.text) != null) {
      setState(() => _error = 'Enter your email first, then tap this again.');
      return;
    }
    await _run(() async {
      await ref.read(authRepositoryProvider).sendLoginCode(_email.text);
      ref.read(pendingCodeProvider.notifier).state =
          PendingCode(email: _email.text.trim().toLowerCase(), purpose: purpose, next: widget.next);
      if (mounted) context.push(CoreRoutes.verify);
    });
  }

  Future<void> _google() => _run(() => ref.read(authRepositoryProvider).signInWithGoogle(next: widget.next));

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final google = ref.watch(googleSignInProvider).valueOrNull ?? false;
    return AuthLayout(
      side: AuthSide.signIn,
      title: 'Welcome back',
      subtitle: 'Sign in to your Health Pro account',
      onBack: () => context.go(CoreRoutes.welcome),
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Email address', prefixIcon: Icon(Icons.mail_outline_rounded)),
                  validator: Validators.email,
                ),
                const SizedBox(height: 10),
                CodeBoxes(
                  key: _boxes,
                  card: true,
                  controller: _code,
                  hidden: _hide,
                  onToggleHidden: () => setState(() => _hide = !_hide),
                  autofillHints: const [AutofillHints.password],
                  // The sixth digit signs them in: no button to press.
                  onCompleted: (_) => _signIn(),
                  onSubmitted: (_) => _signIn(),
                  validator: Validators.signInCode,
                  footer: Center(
                    child: TextButton(
                      onPressed: _busy ? null : () => _sendCode(CodePurpose.resetCode),
                      style: TextButton.styleFrom(
                        foregroundColor: context.brand.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        textStyle: const TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      child: const Text('Forgot code?'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_error != null) ...[AuthError(_error!), const SizedBox(height: 10)],
        // No icon: in the light it ends in the Welcome page's arrow.
        AuthPrimaryButton(label: 'Sign in', busy: _busy, onPressed: _codeComplete ? _signIn : null),
        // No "Email me a code instead": Forgot code? emails one too, and its
        // next page can be skipped to go on signing in with emailed codes.
        if (google) ...[
          const SizedBox(height: 14),
          const AuthDivider(text: 'or continue with'),
          const SizedBox(height: 12),
          _GoogleButton(label: 'Continue with Google', onPressed: _busy ? null : _google),
        ],
        // Last of the ways in (until it's installed): signing in comes first.
        const InstallAppButton(),
        const SizedBox(height: 8),
        AuthSwitchLink(
          question: "Don't have an account?",
          action: 'Sign up',
          // The same page (or panel) stays; only what's on it changes.
          onPressed: () => context.replace(CoreRoutes.signUpFor(widget.next)),
        ),
      ],
    );
  }
}

/// What someone signs up to do. One account all the same: it only decides
/// where they go once signed up, and they can do the others later.
enum _Plan { member, trainer, organisation }

class SignUpScreen extends ConsumerStatefulWidget {
  final String? next;

  const SignUpScreen({super.key, this.next});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> with _GoogleReturns {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;
  String? _error;

  /// What they're here to do. Coming from Register your organisation, that's
  /// already chosen.
  late _Plan _plan = (widget.next ?? '').startsWith(CoreRoutes.registerVenue) ? _Plan.organisation : _Plan.member;

  @override
  void initState() {
    super.initState();
    listenForGoogleReturns((message) => setState(() => _error = message));
  }

  /// Where they go once signed up: where they were going, if anywhere (a
  /// place's page offers both Ask to join and Apply as a trainer); else a
  /// trainer makes their trainer profile and an organisation registers.
  String? get _next => switch (_plan) {
        _Plan.member => widget.next,
        _Plan.trainer => widget.next ?? ref.read(trainerSignUpRouteProvider),
        _Plan.organisation => widget.next ?? CoreRoutes.registerVenue,
      };

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final phone = _phone.text.trim().isEmpty ? null : Validators.normalizePhone(_phone.text);
      await ref.read(authRepositoryProvider).sendSignUpCode(email: _email.text, fullName: _name.text, phone: phone);
      ref.read(pendingCodeProvider.notifier).state =
          PendingCode(email: _email.text.trim().toLowerCase(), purpose: CodePurpose.signUp, next: _next);
      if (mounted) context.push(CoreRoutes.verify);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// No form: Google gives their name and email.
  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle(next: _next);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final google = ref.watch(googleSignInProvider).valueOrNull ?? false;
    // 'Work as a trainer' only where a service has trainers (the gym module).
    final trainers = ref.watch(trainerSignUpRouteProvider) != null;
    final plan = !trainers && _plan == _Plan.trainer ? _Plan.member : _plan;
    return AuthLayout(
      side: AuthSide.join,
      title: 'Create your account',
      subtitle: 'Get started with Health Pro today',
      // Long, and open: it scrolls on a short window rather than shrinking.
      scrolls: true,
      onBack: () => context.go(CoreRoutes.welcome),
      children: [
        _PlanChoice(plan: plan, trainers: trainers, onChanged: _busy ? null : (p) => setState(() => _plan = p)),
        const SizedBox(height: 26),
        const _PartTitle('Your details'),
        const SizedBox(height: 10),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Full name *', prefixIcon: Icon(Icons.person_outline_rounded)),
                  validator: (v) => Validators.required(v, 'Your name'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Email address *', prefixIcon: Icon(Icons.mail_outline_rounded)),
                  validator: Validators.email,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  onFieldSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    labelText: 'Phone number',
                    helperText: 'Optional: so the places you join can reach you',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  validator: Validators.phone,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _NextSteps(plan: plan),
        if (_error != null) ...[const SizedBox(height: 14), AuthError(_error!)],
        const SizedBox(height: 22),
        AuthPrimaryButton(label: 'Sign up', busy: _busy, onPressed: _submit),
        if (google) ...[
          const SizedBox(height: 20),
          const AuthDivider(),
          const SizedBox(height: 16),
          _GoogleButton(label: 'Sign up with Google', onPressed: _busy ? null : _google),
          const SizedBox(height: 4),
        ],
        const SizedBox(height: 8),
        const LegalLinks(lead: 'By signing up, you agree to the'),
        const SizedBox(height: 6),
        AuthSwitchLink(
          question: 'Already have an account?',
          action: 'Sign in here',
          onPressed: () =>
              context.replace(widget.next == null ? CoreRoutes.signIn : CoreRoutes.signInFor(widget.next!)),
        ),
      ],
    );
  }
}

/// 'How will you use Health Pro?': as a member, a trainer or an
/// organisation, each in plain words. One account for all three; the
/// choice only says where they go first.
class _PlanChoice extends StatelessWidget {
  final _Plan plan;

  /// Whether a service has trainers ('Trainer' is offered).
  final bool trainers;
  final ValueChanged<_Plan>? onChanged;

  const _PlanChoice({required this.plan, required this.trainers, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final options = [
      (_Plan.member, Icons.how_to_reg_rounded, 'Member', 'I want to join a gym, pool, studio or wellness centre'),
      if (trainers) (_Plan.trainer, Icons.sports_rounded, 'Trainer', 'I coach or train people at one or more places'),
      (_Plan.organisation, Icons.storefront_rounded, 'Organisation', 'I run a gym, pool, studio or centre'),
    ];
    return Semantics(
      container: true,
      label: 'How will you use Health Pro? Choose one.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _PartTitle('How will you use Health Pro?'),
          const SizedBox(height: 4),
          Text('Choose one. You can do the others later with the same account.',
              style: TextStyle(fontSize: 13.5, height: 1.35, color: brand.muted)),
          const SizedBox(height: 12),
          for (final (i, (value, icon, title, text)) in options.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            _PlanTile(
              icon: icon,
              title: title,
              text: text,
              selected: plan == value,
              onTap: onChanged == null ? null : () => onChanged!(value),
            ),
          ],
        ],
      ),
    );
  }
}

/// A part of the sign-up page ('How will you use Health Pro?', 'Your
/// details'): plain and big enough to read first.
class _PartTitle extends StatelessWidget {
  final String text;

  const _PartTitle(this.text);

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text,
            style: TextStyle(fontFamily: brandFont, fontSize: 17, fontWeight: FontWeight.w700, color: context.brand.ink)),
      );
}

/// Under the form: what happens after Sign up, in short numbered lines, the
/// last one for what they chose.
class _NextSteps extends StatelessWidget {
  final _Plan plan;

  const _NextSteps({required this.plan});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final steps = [
      'We email you a 6-digit code. Type it in to confirm your email.',
      'Choose your own 6-digit code. You sign in with it, on the website and in the app.',
      switch (plan) {
        _Plan.member => 'Find a place and ask to join, or go to its front desk.',
        _Plan.trainer => 'Make your trainer profile, then apply at the places you train. Each place checks it.',
        _Plan.organisation => 'Register your place. The Health Pro team checks it before it goes live.',
      },
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: brand.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: brand.accent.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('What happens next',
              style: TextStyle(fontFamily: brandFont, fontSize: 14.5, fontWeight: FontWeight.w700, color: brand.ink)),
          for (final (i, step) in steps.indexed) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: brand.accent, shape: BoxShape.circle),
                  child: Text('${i + 1}',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800, height: 1)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(step, style: TextStyle(fontSize: 14, height: 1.4, color: brand.body))),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One choice on [_PlanChoice]: its icon, what it is, a line on it, and a
/// check when chosen.
class _PlanTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final bool selected;
  final VoidCallback? onTap;

  const _PlanTile({required this.icon, required this.title, required this.text, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final radius = BorderRadius.circular(brand.isLight ? 18 : 14);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.hover),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              color: selected ? brand.accent.withValues(alpha: 0.08) : brand.card,
              borderRadius: radius,
              border: Border.all(color: selected ? brand.accent : brand.fieldBorder, width: selected ? 1.6 : 1),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: brand.accent.withValues(alpha: selected ? 0.16 : 0.08),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 22, color: brand.accentText),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(fontFamily: brandFont, fontSize: 16, fontWeight: FontWeight.w700, color: brand.ink)),
                      const SizedBox(height: 2),
                      Text(text, style: TextStyle(fontSize: 14, height: 1.35, color: brand.body)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                    size: 24, color: selected ? brand.accent : brand.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// In the apps, Google opens in a browser over the page; when it comes back
/// unfinished (an account that's turned off, cancelled), the page says why.
/// (The website reads it from the address as it starts: SignInReturn.)
mixin _GoogleReturns<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  StreamSubscription<String>? _googleReturns;

  void listenForGoogleReturns(void Function(String message) show) {
    if (kIsWeb) return;
    _googleReturns = ref.read(authRepositoryProvider).unfinishedSignIns.listen((message) {
      if (mounted) show(message);
    });
  }

  @override
  void dispose() {
    _googleReturns?.cancel();
    super.dispose();
  }
}

/// Google's own 'G' (as its sign-in branding asks) on the soft-bordered button.
class _GoogleButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _GoogleButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => AuthSecondaryButton(
        label: label,
        leading: Image.asset('assets/auth/google_g.png', package: HealthProLogo.package, width: 20, height: 20),
        onPressed: onPressed,
      );
}

class VerifyCodeScreen extends ConsumerStatefulWidget {
  const VerifyCodeScreen({super.key});

  @override
  ConsumerState<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends ConsumerState<VerifyCodeScreen> {
  static const resendSeconds = 45;

  final _code = TextEditingController();
  final _boxes = GlobalKey<CodeBoxesState>();
  bool _busy = false;
  String? _error;
  int _wait = resendSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _wait = resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _wait <= 1) t.cancel();
      if (mounted) setState(() => _wait = (_wait - 1).clamp(0, resendSeconds));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify(PendingCode pending) async {
    if (_code.text.trim().length != 6) {
      setState(() => _error = 'Enter the 6 digits from the email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = ref.read(authRepositoryProvider);
      Future<void> verify() => auth.verifyCode(email: pending.email, code: _code.text);
      // Checked on the code's card: Login successful over the page while the
      // next one opens behind it.
      final boxes = _boxes.currentState;
      await (boxes == null
          ? verify()
          : boxes.check(
              verify,
              title: 'Login successful',
              message: switch (pending.purpose) {
                CodePurpose.signUp => 'Welcome to Health Pro. Taking you in…',
                CodePurpose.resetCode => 'Now choose your new sign-in code.',
                _ => 'Welcome back. Taking you in…',
              },
            ));
      ref.read(pendingCodeProvider.notifier).state = null;
      if (!mounted) return;
      if (pending.choosesCode) {
        final next = pending.next;
        context.go(next == null ? CoreRoutes.setCode : '${CoreRoutes.setCode}?next=${Uri.encodeComponent(next)}');
      } else {
        context.go(pending.next ?? CoreRoutes.home);
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend(PendingCode pending) async {
    try {
      // Supabase made the account with the first sign-up code (its name
      // went with it), so a repeat is a plain sign-in code.
      await ref.read(authRepositoryProvider).sendLoginCode(pending.email);
      _startTimer();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A new code is on its way.')));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(pendingCodeProvider);
    if (pending == null) {
      return AuthLayout(
        side: AuthSide.signIn,
        title: 'Start again',
        subtitle: 'Ask for a new code from the sign-in page.',
        children: [
          AuthPrimaryButton(
            label: 'Go to sign in',
            icon: Icons.arrow_forward_rounded,
            onPressed: () => context.go(CoreRoutes.signIn),
          ),
        ],
      );
    }
    return AuthLayout(
      side: pending.purpose == CodePurpose.signUp ? AuthSide.join : AuthSide.signIn,
      title: 'Check your email',
      subtitle: 'We emailed a 6-digit code to',
      children: [
        // Where it went, with the letter that's on its way.
        Transform.translate(
          offset: const Offset(0, -12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
              decoration: BoxDecoration(
                color: context.brand.accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: context.brand.accent.withValues(alpha: 0.22)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _SentMail(),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      pending.email,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.brand.accentText),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        CodeBoxes(
          key: _boxes,
          card: true,
          controller: _code,
          label: 'Enter your code',
          autofocus: true,
          autofillHints: const [AutofillHints.oneTimeCode],
          showPaste: true,
          refused: _error != null,
          onCompleted: (_) {
            if (!_busy) _verify(pending);
          },
          onSubmitted: (_) => _verify(pending),
          // Where it may be, and another on its way, at the card's foot.
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 6),
              FadeSlideIn(
                delay: const Duration(milliseconds: 700),
                offset: 6,
                child: Text(
                  "Can't see it? Check your spam folder.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: context.brand.muted),
                ),
              ),
              _resendLine(pending),
            ],
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 14), AuthError(_error!)],
        const SizedBox(height: 14),
        AuthPrimaryButton(
          label: 'Continue',
          icon: Icons.arrow_forward_rounded,
          busy: _busy,
          onPressed: () => _verify(pending),
        ),
      ],
    );
  }

  // The wait for another code: a ring running down; then the way to ask,
  // popping in.
  Widget _resendLine(PendingCode pending) {
    return Center(
      child: AnimatedSwitcher(
        duration: Motion.of(context, Motion.page),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(CurvedAnimation(parent: a, curve: Motion.pop)), child: child),
        ),
        child: _wait > 0
            ? Padding(
                key: const ValueKey('wait'),
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: _wait / resendSeconds),
                        duration: Motion.of(context, const Duration(seconds: 1)),
                        builder: (context, v, _) => CircularProgressIndicator(
                          value: v,
                          strokeWidth: 2.5,
                          color: context.brand.accent,
                          backgroundColor: context.brand.accent.withValues(alpha: 0.15),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Send a new code in $_wait s',
                      style: TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w700, fontSize: 14, color: context.brand.muted),
                    ),
                  ],
                ),
              )
            : TextButton.icon(
                key: const ValueKey('ready'),
                onPressed: () => _resend(pending),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Send a new code'),
                style: TextButton.styleFrom(
                  foregroundColor: context.brand.accent,
                  textStyle: const TextStyle(fontFamily: brandFont, fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ),
      ),
    );
  }
}

/// A letter on its way: an orange badge that pops in, the envelope sliding
/// into it, ringing out a few times and floating gently, then resting.
class _SentMail extends StatelessWidget {
  const _SentMail();

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final badge = Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        // In the light, the Welcome page's navy running into blue.
        gradient: brand.isLight
            ? WelcomeColors.brand
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [brand.themedShade(const Color(0xFFFF8A3D)), brand.accent],
              ),
        boxShadow: [BoxShadow(color: brand.accent.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: const Icon(Icons.mark_email_unread_rounded, size: 16, color: Colors.white),
    );
    if (reduceMotion(context)) return badge;
    // Rings going out (three), fading as they grow, under the badge.
    return SizedBox(
      width: 30,
      height: 30,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 3200),
            builder: (context, t, _) {
              if (t == 1 || t < 0.12) return const SizedBox.shrink();
              final r = Motion.ease.transform(((t - 0.12) / 0.88 * 3) % 1);
              return OverflowBox(
                maxWidth: 80,
                maxHeight: 80,
                child: Container(
                  width: 30 * (1 + 0.9 * r),
                  height: 30 * (1 + 0.9 * r),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: brand.accent.withValues(alpha: 0.45 * (1 - r)), width: 2),
                  ),
                ),
              );
            },
          ),
          PopIn(
            delay: const Duration(milliseconds: 240),
            child: GentleFloat(
              distance: 3,
              cycles: 3,
              period: const Duration(milliseconds: 1800),
              child: badge,
            ),
          ),
        ],
      ),
    );
  }
}

/// Choosing the 6-digit code they sign in with, after the emailed code.
class SetCodeScreen extends ConsumerStatefulWidget {
  final String? next;

  const SetCodeScreen({super.key, this.next});

  @override
  ConsumerState<SetCodeScreen> createState() => _SetCodeScreenState();
}

class _SetCodeScreenState extends ConsumerState<SetCodeScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _confirm = TextEditingController();
  final _confirmFocus = FocusNode();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _confirm.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).setSignInCode(_code.text);
      if (mounted) context.go(widget.next ?? CoreRoutes.home);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Their account was made for them with the starting code: they choose
    // their own before going on.
    final forced = ref.watch(authRepositoryProvider).mustChooseCode;
    return AuthLayout(
      side: AuthSide.join,
      title: 'Choose Your 6-Digit Code',
      subtitle: forced
          ? 'Your account started with ${AuthRepository.defaultCode}. Choose a code only you know to go on.'
          : 'Use it with your email to sign in next time, on the website or in the app.',
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CodeBoxes(
                  controller: _code,
                  label: 'New code',
                  hint: 'Choose 6 digits to sign in with',
                  autofocus: true,
                  hidden: _hide,
                  onToggleHidden: () => setState(() => _hide = !_hide),
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  onCompleted: (_) => _confirmFocus.requestFocus(),
                  onSubmitted: (_) => _confirmFocus.requestFocus(),
                  validator: (v) =>
                      Validators.signInCode(v) ??
                      (forced && v == AuthRepository.defaultCode
                          ? 'Choose a code other than ${AuthRepository.defaultCode}'
                          : null),
                ),
                const SizedBox(height: 8),
                CodeBoxes(
                  controller: _confirm,
                  focusNode: _confirmFocus,
                  label: 'Type it again',
                  hidden: _hide,
                  validator: (v) => v != _code.text ? "The codes don't match" : null,
                  onSubmitted: (_) => _save(),
                ),
              ],
            ),
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 14), AuthError(_error!)],
        const SizedBox(height: 14),
        AuthPrimaryButton(label: 'Save code', icon: Icons.verified_user_outlined, busy: _busy, onPressed: _save),
        if (!forced) const SizedBox(height: 10),
        if (!forced) Center(
          child: TextButton(
            onPressed: _busy ? null : () => context.go(widget.next ?? CoreRoutes.home),
            style: TextButton.styleFrom(foregroundColor: context.brand.muted),
            child: const Text('Skip for now (sign in with emailed codes)'),
          ),
        ),
      ],
    );
  }
}

/// Once, right after signing up with Google, which doesn't share a phone
/// number: the one thing the sign-up form asks that Google didn't give.
/// Optional there, so it can be skipped here too; either way it isn't asked
/// again (AuthRepository.mustAddPhone), and they can add it on Account later.
class AddPhoneScreen extends ConsumerStatefulWidget {
  final String? next;

  const AddPhoneScreen({super.key, this.next});

  @override
  ConsumerState<AddPhoneScreen> createState() => _AddPhoneScreenState();
}

class _AddPhoneScreenState extends ConsumerState<AddPhoneScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _finish({required bool skip}) async {
    if (!skip && !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = ref.read(authRepositoryProvider);
      if (!skip) await ref.read(profileRepositoryProvider).updatePhone(auth.userId!, Validators.normalizePhone(_phone.text)!);
      await auth.markPhoneAsked();
      ref.invalidate(myProfileProvider);
      if (mounted) context.go(widget.next ?? CoreRoutes.home);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      side: AuthSide.join,
      title: 'Add Your Phone Number',
      subtitle: "Google doesn't share it. It lets your service reach you about your membership.",
      children: [
        Form(
          key: _form,
          child: TextFormField(
            controller: _phone,
            autofocus: true,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            onFieldSubmitted: (_) => _finish(skip: false),
            decoration: const InputDecoration(labelText: 'Phone number', prefixIcon: Icon(Icons.phone_outlined)),
            validator: (v) => Validators.phone(v, required: true),
          ),
        ),
        if (_error != null) ...[const SizedBox(height: 14), AuthError(_error!)],
        const SizedBox(height: 14),
        AuthPrimaryButton(label: 'Save phone', icon: Icons.check_rounded, busy: _busy, onPressed: () => _finish(skip: false)),
        const SizedBox(height: 10),
        Center(
          child: TextButton(
            onPressed: _busy ? null : () => _finish(skip: true),
            style: TextButton.styleFrom(foregroundColor: context.brand.muted),
            child: const Text('Skip for now (add it on Account later)'),
          ),
        ),
      ],
    );
  }
}
