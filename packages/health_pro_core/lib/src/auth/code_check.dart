import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../sound/ui_sounds.dart';
import '../theme/brand.dart';
import '../theme/welcome_theme.dart';
import '../widgets/motion.dart';

/// The card a sign-in code is typed into (CodeBoxes with `card: true`): soft
/// light at the top, rounded, and lifted off the page. [won] (0 to 1) turns
/// its edge to success's green, glowing, once the code is let in.
BoxDecoration codeCardDecoration(Brand brand, {double won = 0}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(20),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color.alphaBlend(brand.accent.withValues(alpha: 0.05), brand.card), brand.card],
    ),
    border: Border.all(color: Color.lerp(brand.fieldBorder, brand.success.withValues(alpha: 0.65), won)!, width: 1 + 0.4 * won),
    boxShadow: [
      brand.isLight
          ? const BoxShadow(color: Color(0x1417243B), blurRadius: 24, offset: Offset(0, 10))
          : const BoxShadow(color: Color(0x59000000), blurRadius: 30, offset: Offset(0, 14)),
      if (won > 0) BoxShadow(color: brand.success.withValues(alpha: 0.28 * won), blurRadius: 34, spreadRadius: 1),
    ],
  );
}

/// A sign-in code being checked, played over the page (its root overlay, so
/// it stays when signing in moves the app to another page): the page frosts
/// over, the card glides to the middle as the digits lift out of their boxes,
/// spin round and fall away into a ring that counts while the code is checked
/// (rising from the boxes' line to just under the title, over the dial). Let
/// in, the ring turns into a green tick bursting out under "Login successful"
/// with a Verified badge, held a moment while the next page opens behind,
/// then it all fades away. Refused, the digits fly back into their boxes and
/// the page clears. [showAlone] plays it for a sign-in that finished
/// elsewhere (back from Google).
abstract final class CodeCheck {
  /// The code card's padding (CodeBoxes with `card: true`), and this card's.
  static const padding = EdgeInsets.fromLTRB(18, 14, 18, 16);

  /// The title line over the boxes.
  static const titleHeight = 40.0;

  /// The Secure sign-in label over the title while it's checked, and its gap.
  static const _labelRoom = 36.0;

  /// The room at the card's top for the label, title and its line, down to
  /// the middle of the ring (the boxes' line on the page) for boxes
  /// [rowHeight] high.
  static double headRoom(double rowHeight) => padding.top + _labelRoom + titleHeight + 22 + 46 + rowHeight * 0.51;

  /// Under the ring's middle: the tick, the Verified badge and the card's foot.
  static const _footRoom = 92.0;

  /// Starts it over [card] (the card on the page), its digits from [row] (the
  /// boxes): [digits] as they show there, [label] and [hint] the card's.
  static CodeCheckRun show(
    BuildContext context, {
    required RenderBox card,
    required RenderBox row,
    required List<String> digits,
    required String label,
    String? hint,
  }) {
    final overlay = Overlay.of(context, rootOverlay: true);
    final box = overlay.context.findRenderObject()! as RenderBox;
    Rect where(RenderBox b) => MatrixUtils.transformRect(b.getTransformTo(box), Offset.zero & b.size);
    final cardRect = where(card), rowRect = where(row);
    // The sign-in pages' theme, whatever the page that opens behind it.
    final theme = Theme.of(context);
    final run = CodeCheckRun._();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Theme(
        data: theme,
        child: Material(
          type: MaterialType.transparency,
          child: _CodeCheckView(
            run: run,
            card: cardRect,
            row: rowRect.shift(-cardRect.topLeft),
            digits: digits,
            label: label,
            hint: hint,
            onGone: entry.remove,
          ),
        ),
      ),
    );
    overlay.insert(entry);
    return run;
  }

  /// The same check with no card on the page behind it: a sign-in that
  /// finished elsewhere (back from Google), in the middle of the screen over
  /// [overlay], "[title]" and [message] while it's checked, [mark] (Google's
  /// 'G') in the ring. Say how it went on the run it gives.
  static CodeCheckRun showAlone(OverlayState overlay, {required String title, required String message, Widget? mark}) {
    final screen = (overlay.context.findRenderObject()! as RenderBox).size;
    final width = math.min(400.0, screen.width - 40);
    const ring = 46.0;
    final middle = headRoom(ring);
    final card = Rect.fromCenter(center: screen.center(Offset.zero), width: width, height: middle + _footRoom);
    final run = CodeCheckRun._();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      // In the sign-in pages' look, as the page they came from.
      builder: (_) => WelcomeTheme(
        child: Material(
          type: MaterialType.transparency,
          child: _CodeCheckView(
            run: run,
            card: card,
            row: Rect.fromCenter(center: Offset(width / 2, middle), width: 0, height: ring),
            digits: const [],
            label: '',
            hint: null,
            checking: (title, message),
            mark: mark,
            onGone: entry.remove,
          ),
        ),
      ),
    );
    overlay.insert(entry);
    return run;
  }
}

/// One sign-in being checked ([CodeCheck.show], [CodeCheck.showAlone]): say how it went.
class CodeCheckRun {
  CodeCheckRun._();

  final _verdict = Completer<({bool letIn, String title, String message})>();
  final _gone = Completer<void>();

  /// Let in: the tick under [title] and [message]; it goes on its own.
  void letIn({required String title, required String message}) {
    if (!_verdict.isCompleted) _verdict.complete((letIn: true, title: title, message: message));
  }

  /// Refused: the digits fly back into their boxes. Done once the page is clear.
  Future<void> refuse() {
    if (!_verdict.isCompleted) _verdict.complete((letIn: false, title: '', message: ''));
    return _gone.future;
  }
}

class _CodeCheckView extends StatefulWidget {
  final CodeCheckRun run;

  /// The card, in the overlay; the boxes, in the card.
  final Rect card;
  final Rect row;

  final List<String> digits;
  final String label;
  final String? hint;
  final VoidCallback onGone;

  /// The title and its line while it's checked.
  final (String, String) checking;

  /// In the ring while it counts: a lock, else this (Google's 'G').
  final Widget? mark;

  const _CodeCheckView({
    required this.run,
    required this.card,
    required this.row,
    required this.digits,
    required this.label,
    required this.hint,
    required this.onGone,
    this.checking = ('Verifying…', 'Checking your code securely.'),
    this.mark,
  });

  /// No card on the page behind it (CodeCheck.showAlone).
  bool get alone => digits.isEmpty;

  @override
  State<_CodeCheckView> createState() => _CodeCheckViewState();
}

/// A bit of the tick's burst: which way, how far, how big, its colour (of
/// four) and its spin.
typedef _Bit = ({double angle, double reach, double size, bool round, int colour, double spin});

class _CodeCheckViewState extends State<_CodeCheckView> with TickerProviderStateMixin {
  /// The frost and the card coming over the page (and leaving if refused).
  late final AnimationController _in = AnimationController(vsync: this, duration: Motion.modal);

  /// The digits flying out and away, and the ring arriving.
  late final AnimationController _scatter = AnimationController(vsync: this, duration: Motion.scatter);

  /// The ring's count, 0 to 1.
  late final AnimationController _count = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  /// The tick, its burst and badge.
  late final AnimationController _win = AnimationController(vsync: this, duration: Motion.celebrate);

  /// All of it fading away.
  late final AnimationController _out = AnimationController(vsync: this, duration: Motion.modal);

  /// The card gliding to the middle of the screen (from the side panel on a
  /// computer) as the digits lift; back to its place if refused.
  late final AnimationController _centre = AnimationController(vsync: this, duration: Motion.card);

  late String _title = widget.checking.$1;
  late String? _message = widget.checking.$2;
  bool _won = false;

  late final List<_Bit> _bits = () {
    final random = math.Random(11);
    return [
      for (var i = 0; i < 26; i++)
        (
          angle: i / 26 * math.pi * 2 + random.nextDouble() * 0.4,
          reach: 24 + random.nextDouble() * 56,
          size: 3 + random.nextDouble() * 4,
          round: random.nextBool(),
          colour: i % 4,
          spin: random.nextDouble() * 6 - 3,
        ),
    ];
  }();

  @override
  void initState() {
    super.initState();
    _in.forward();
    _centre.forward();
    // With no digits to fly round, the ring comes straight away.
    _scatter.forward(from: widget.alone ? 0.7 : 0).whenComplete(() {
      // Counting, slower and slower, until the answer comes.
      if (mounted && !_won && _count.value == 0) _count.animateTo(0.92, curve: Curves.easeOutCubic);
    });
    widget.run._verdict.future.then(_settle);
  }

  @override
  void dispose() {
    for (final c in [_in, _scatter, _count, _centre, _win, _out]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _settle(({bool letIn, String title, String message}) verdict) async {
    try {
      if (verdict.letIn) {
        // The digits finish flying and the ring counts a moment first.
        if (_scatter.isAnimating) await _scatter.forward();
        if (!mounted) return;
        if (_count.value == 0) _count.animateTo(0.92, curve: Curves.easeOutCubic);
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (!mounted) return;
        await _count.animateTo(1, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        if (!mounted) return;
        setState(() {
          _won = true;
          _title = verdict.title;
          _message = verdict.message;
        });
        UiSounds.play(UiSound.success);
        await _win.forward();
        if (!mounted) return;
        await _out.forward();
      } else if (widget.alone) {
        // No card to go back to: it fades away.
        _count.stop();
        await _out.forward();
      } else {
        setState(() {
          _title = widget.label;
          _message = widget.hint;
        });
        _count.stop();
        // The card back to its place as the digits fly back into its boxes.
        await Future.wait([
          _scatter.animateBack(0, duration: const Duration(milliseconds: 520), curve: Curves.easeInOutCubic),
          _centre.reverse().orCancel.catchError((Object _) {}),
        ]);
        if (!mounted) return;
        await _in.reverse();
      }
    } finally {
      if (mounted) widget.onGone();
      if (!widget.run._gone.isCompleted) widget.run._gone.complete();
    }
  }

  /// Where [t] is between [a] and [b], 0 to 1, along [curve].
  static double _seg(double t, double a, double b, [Curve curve = Curves.linear]) =>
      curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  /// How much taller the card grows at its top: room over the digits flying
  /// round for the label, title and its line (the card on the page may have
  /// none of them).
  double get _grow => math.max(0.0, CodeCheck.headRoom(widget.row.height) - widget.row.center.dy);

  /// How far the ring rises as the card comes to the middle: from the boxes'
  /// line up to just under the title, when the card on the page has more over
  /// its boxes (the dial), the card drawn up with it.
  double get _rise => math.max(0.0, widget.row.center.dy - CodeCheck.headRoom(widget.row.height));

  /// The boxes, in the card as it is now (taller at its top).
  Rect _row = Rect.zero;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: Listenable.merge([_in, _scatter, _count, _centre, _win, _out]),
        builder: (context, _) {
          final out = Motion.easeIn.transform(_out.value);
          final shown = Motion.ease.transform(_in.value) * (1 - out);
          final frost = shown * (0.86 + 0.14 * _seg(_win.value, 0, 0.25));
          // Taller at its top as it comes over the page, the digits staying put.
          final grow = _grow * Motion.ease.transform(_in.value);
          final typed = Rect.fromLTRB(widget.card.left, widget.card.top - grow, widget.card.right, widget.card.bottom);
          // To the card's middle as it comes to the screen's (the boxes on the page leave room for the
          // eye at their end), so the ring and tick sit centred under the title.
          final centred = Motion.easeInOut.transform(_centre.value);
          final across = (widget.card.width / 2 - widget.row.center.dx) * centred;
          _row = widget.row.shift(Offset(across, grow - _rise * centred));
          // From where it was typed to the middle of the screen, let in; its
          // foot (Forgot code? on the page) drawn up under the badge.
          final screen = Offset.zero & box.biggest;
          final fit = math.min(typed.height, _row.center.dy + CodeCheck._footRoom);
          final middle = Rect.fromCenter(center: screen.center, width: typed.width, height: fit);
          final card = Rect.lerp(typed, middle, Motion.easeInOut.transform(_centre.value))!;
          return Stack(
            children: [
              // The page behind, frosted over and closed to taps meanwhile.
              Positioned.fill(
                child: AbsorbPointer(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8 * shown, sigmaY: 8 * shown),
                    child: ColoredBox(color: brand.background.withValues(alpha: frost)),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: card,
                child: Opacity(
                  opacity: 1 - out,
                  child: Transform.scale(scale: 1 - 0.04 * out, child: _card(context, brand, shown)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _card(BuildContext context, Brand brand, double shown) {
    final w = _win.value;
    final centre = _row.center;
    // Lifted higher off the frosted page as it comes to the middle.
    final lift = Motion.ease.transform(_centre.value) * _in.value;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: brand.pick(const Color(0xFF0C1C18), Colors.black).withValues(alpha: (brand.isLight ? 0.16 : 0.4) * lift),
                  blurRadius: 64,
                  spreadRadius: -6,
                  offset: const Offset(0, 28),
                ),
              ],
            ),
          ),
        ),
        // Over the card on the page, the same, so only what's in it changes.
        Positioned.fill(
          child: Opacity(
            opacity: (_in.value).clamp(0.0, 1.0),
            child: DecoratedBox(decoration: codeCardDecoration(brand, won: _won ? _seg(w, 0.1, 0.4) : 0)),
          ),
        ),
        Positioned(
          left: CodeCheck.padding.left,
          right: CodeCheck.padding.right,
          top: CodeCheck.padding.top,
          child: Opacity(opacity: _in.value, child: _heading(brand)),
        ),
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // A line of the brand's colour along its top, as the sign-in card has; success's
                // green once let in.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 3,
                  child: Opacity(
                    opacity: lift,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          for (final a in [0.0, 1.0, 0.0])
                            Color.lerp(brand.accent, brand.success, _won ? _seg(w, 0.1, 0.4) : 0)!.withValues(alpha: a),
                        ]),
                      ),
                    ),
                  ),
                ),
                if (_won) Positioned.fill(child: CustomPaint(painter: _BurstPainter(this, centre, brand))),
                for (var i = 0; i < widget.digits.length; i++) _tile(brand, i),
                _ring(brand, centre),
                if (_won) ..._tick(brand, centre),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _heading(Brand brand) {
    // The old line gone before the new one comes up, never both at once.
    Widget swap(Widget child) => AnimatedSwitcher(
          duration: Motion.card,
          switchInCurve: const Interval(0.45, 1, curve: Motion.ease),
          switchOutCurve: const Interval(0.55, 1, curve: Motion.easeIn),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a), child: child),
          ),
          child: child,
        );
    final message = _message;
    // Secure sign-in in a soft pill over the title; success's green once let in.
    final tint = Color.lerp(brand.accent, brand.success, _won ? _seg(_win.value, 0.1, 0.4) : 0)!;
    final label = Center(
      child: Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: tint.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_won ? Icons.verified_user_rounded : Icons.shield_outlined, size: 13, color: brand.pick(brand.accentText, tint)),
            const SizedBox(width: 6),
            Text(
              'SECURE SIGN-IN',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: brand.pick(brand.accentText, tint)),
            ),
          ],
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Only while it's checked: the card on the page has no room for it.
        Opacity(
          opacity: Motion.ease.transform(_centre.value),
          child: SizedBox(height: CodeCheck._labelRoom, child: Align(alignment: Alignment.topCenter, child: label)),
        ),
        SizedBox(
          height: CodeCheck.titleHeight,
          child: Center(
            child: swap(Text(_title,
                key: ValueKey(_title),
                style: TextStyle(fontFamily: displayFont, fontSize: 20, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.15, color: brand.ink))),
          ),
        ),
        if (message != null)
          swap(Text(message,
              key: ValueKey(message), textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: brand.muted))),
      ],
    );
  }

  /// Digit [i]: from its box up into a ring of them, round, then falling into
  /// the middle as it fades.
  Widget _tile(Brand brand, int i) {
    final n = widget.digits.length;
    final row = _row;
    final size = row.height;
    final gap = n > 1 ? (row.width - n * size) / (n - 1) : 0.0;
    final slot = Offset(row.left + size / 2 + i * (size + gap), row.center.dy);
    final s = _scatter.value;
    final lift = _seg(s, 0.025 * i, 0.34 + 0.025 * i, Curves.easeOutCubic);
    final orbit = _seg(s, 0.3, 0.74, Curves.easeInOutSine);
    final fall = _seg(s, 0.66, 0.92, Curves.easeInCubic);
    final turn = i.isEven ? 1.0 : -1.0;
    final angle = -math.pi / 2 + i * math.pi * 2 / n + orbit * 1.9;
    final radius = 42 * (1 - fall);
    final ringAt = row.center + Offset(math.cos(angle), math.sin(angle)) * radius;
    final at = Offset.lerp(slot, ringAt, lift)!;
    final scale = (1 - 0.28 * lift) * (1 - 0.75 * fall);
    final digit = widget.digits[i];
    return Positioned(
      left: at.dx - size / 2,
      top: at.dy - size / 2,
      width: size,
      height: size,
      child: Opacity(
        opacity: 1 - fall,
        child: Transform.rotate(
          angle: turn * (lift * (0.6 + 0.12 * i) + orbit * math.pi / 2 + fall * math.pi / 2),
          child: Transform.scale(
            scale: scale,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color.alphaBlend(brand.accent.withValues(alpha: 0.07), brand.pick(Color.alphaBlend(brand.ink.withValues(alpha: 0.025), brand.card), brand.card)),
                borderRadius: BorderRadius.circular(size * 0.26),
                border: Border.all(color: brand.accent.withValues(alpha: 0.45 + 0.55 * lift), width: 1 + 0.6 * lift),
                boxShadow: [BoxShadow(color: brand.accent.withValues(alpha: 0.12 + 0.22 * lift), blurRadius: 10 + 6 * lift)],
              ),
              child: Center(
                child: Text(
                  digit,
                  style: TextStyle(fontSize: (size * 0.42).clamp(18.0, 24.0), fontWeight: FontWeight.w800, color: brand.ink),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The ring counting while the code is checked; gone into the tick.
  Widget _ring(Brand brand, Offset centre) {
    const size = 66.0;
    final arrive = _seg(_scatter.value, 0.78, 1, Motion.pop);
    final gone = _won ? _seg(_win.value, 0, 0.15, Motion.easeIn) : 0.0;
    final opacity = (arrive * (1 - gone)).clamp(0.0, 1.0);
    if (opacity == 0) return const SizedBox.shrink();
    return Positioned(
      left: centre.dx - size / 2,
      top: centre.dy - size / 2,
      width: size,
      height: size,
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: 0.5 + 0.5 * arrive,
          child: CustomPaint(
            painter: _RingPainter(_count.value, brand.accent),
            // A lock (or Google's 'G') on a white disc in the middle.
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: brand.card,
                  boxShadow: [BoxShadow(color: brand.accent.withValues(alpha: 0.18), blurRadius: 10, offset: const Offset(0, 3))],
                ),
                child: widget.mark ?? Icon(Icons.lock_rounded, size: 18, color: brand.accentText),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The green disc swelling out of the ring and settling with its tick
  /// drawing in, and the Verified badge under it.
  List<Widget> _tick(Brand brand, Offset centre) {
    const size = 58.0;
    final w = _win.value;
    final grow = _seg(w, 0, 0.22, Motion.ease);
    final settle = _seg(w, 0.22, 0.5, Motion.pop);
    final scale = settle == 0 ? 0.6 + 0.9 * grow : 1.5 - 0.5 * settle;
    final light = Color.lerp(brand.success, Colors.white, 0.25)!;
    final badge = _seg(w, 0.48, 0.66, Motion.pop);
    return [
      Positioned(
        left: centre.dx - size / 2,
        top: centre.dy - size / 2,
        width: size,
        height: size,
        child: Transform.scale(
          scale: scale,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [light, brand.success]),
              boxShadow: [
                BoxShadow(color: brand.success.withValues(alpha: 0.5 - 0.15 * settle), blurRadius: 40 - 18 * settle, spreadRadius: 2),
              ],
            ),
            child: CustomPaint(painter: _TickPainter(_seg(w, 0.28, 0.55, Motion.ease))),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: centre.dy + size / 2 + 10,
        child: Center(
          child: Opacity(
            opacity: badge.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 0.6 + 0.4 * badge,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 4, 11, 4),
                decoration: BoxDecoration(
                  color: brand.success,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [BoxShadow(color: brand.success.withValues(alpha: 0.35), blurRadius: 10)],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified_rounded, size: 12, color: Colors.white),
                    SizedBox(width: 4),
                    Text(
                      'VERIFIED',
                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.4),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

/// A ring filling to [progress], glowing at its edge.
class _RingPainter extends CustomPainter {
  final double progress;
  final Color colour;

  const _RingPainter(this.progress, this.colour);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 4;
    canvas.drawCircle(c, r + 9, Paint()..color = colour.withValues(alpha: 0.06));
    canvas.drawCircle(
        c, r, Paint()..color = colour.withValues(alpha: 0.14)..style = PaintingStyle.stroke..strokeWidth = 4);
    if (progress <= 0) return;
    final arc = Rect.fromCircle(center: c, radius: r);
    final sweep = math.pi * 2 * progress.clamp(0.0, 1.0);
    canvas.drawArc(
      arc,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = colour.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawArc(
      arc,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = colour
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress || old.colour != colour;
}

/// The tick, drawn in as [progress] goes from 0 to 1.
class _TickPainter extends CustomPainter {
  final double progress;

  const _TickPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.29, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.66)
      ..lineTo(size.width * 0.72, size.height * 0.37);
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * progress), paint);
    }
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.progress != progress;
}

/// The tick's burst: bits of colour flying out from [centre], spinning and
/// fading.
class _BurstPainter extends CustomPainter {
  final _CodeCheckViewState view;
  final Offset centre;
  final Brand brand;

  _BurstPainter(this.view, this.centre, this.brand);

  @override
  void paint(Canvas canvas, Size size) {
    final w = view._win.value;
    final b = _CodeCheckViewState._seg(w, 0.2, 0.8, Curves.easeOutCubic);
    final fade = 1 - _CodeCheckViewState._seg(w, 0.45, 0.85);
    if (b <= 0 || fade <= 0) return;
    final colours = [brand.success, brand.accent, brand.highlight, Color.lerp(brand.success, Colors.white, 0.4)!];
    for (final bit in view._bits) {
      // Wider than tall, round the tick, clear of the title over it.
      final d = 30 + bit.reach * b;
      final at = centre + Offset(math.cos(bit.angle) * d * 1.3, math.sin(bit.angle) * d * 0.7);
      final paint = Paint()..color = colours[bit.colour].withValues(alpha: 0.9 * fade);
      if (bit.round) {
        canvas.drawCircle(at, bit.size / 2, paint);
      } else {
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.rotate(bit.spin * b);
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: bit.size, height: bit.size), paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => true;
}
