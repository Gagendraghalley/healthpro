import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'ui_sounds.dart';

/// A sound whenever something that can be pressed is pressed, across the
/// whole app (HealthProApp puts it round every page): whatever shows the hand
/// pointer, and not text fields, plain text or anything turned off. A scroll
/// or drag that starts on one, a long hold, or a right click stays quiet.
///
/// Each kind its own, by what it tells screen readers it is: a switch or tick
/// box latches on or off (UiSound.toggleOn, .toggleOff), and so does a row
/// read out as one with its switch (MergeSemantics, a SwitchListTile); a tab,
/// menu or list row, chip or radio pops (.select); a button, and anything
/// else, ticks (.tap).
class TapSounds extends StatefulWidget {
  final Widget child;

  const TapSounds({super.key, required this.child});

  /// The sound for pressing at [position]; null when nothing there can be
  /// pressed (the nearest mouse region that sets a pointer doesn't show the hand).
  ///
  /// From the finger outwards: a button (and nothing more particular inside
  /// it) decides at once; a toggle or pick goes on looking, up to the row it's
  /// read out with or the next thing that can be pressed, for a switch it's part of.
  static UiSound? soundAt(Offset position, int viewId) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, position, viewId);
    var pressables = 0;
    UiSound? kind;
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderMouseRegion && target.cursor != MouseCursor.defer) {
        if (pressables == 0 && target.cursor != SystemMouseCursors.click) return null;
        if (target.cursor == SystemMouseCursors.click && (++pressables > 1 && kind != null || kind == UiSound.tap)) break;
      }
      if (target is SemanticsAnnotationsMixin) {
        // A slider has its own sound when let go (the volume's chime), or none.
        if (target.properties.slider == true) return null;
        final said = _kind(target.properties);
        if (said == UiSound.tap && kind == null) {
          kind = said;
          if (pressables > 0) break;
        } else if (said != null) {
          kind = _stronger(kind, said);
        }
      }
      if (target is RenderMergeSemantics && pressables > 0) {
        kind = _stronger(kind, _within(target));
        break;
      }
    }
    return pressables > 0 ? kind ?? UiSound.tap : null;
  }

  /// What a widget says it is (null: it doesn't say).
  static UiSound? _kind(SemanticsProperties p) {
    if (p.toggled != null) return p.toggled! ? UiSound.toggleOff : UiSound.toggleOn;
    // A tick box (chips on the web, and radios, say checked too).
    if (p.checked != null && p.button != true && p.inMutuallyExclusiveGroup != true) {
      return p.checked! ? UiSound.toggleOff : UiSound.toggleOn;
    }
    if (p.selected != null || p.checked != null) return UiSound.select;
    if (p.button == true || p.link == true) return UiSound.tap;
    return null;
  }

  /// A switch beats a pick, a pick beats a plain tap.
  static UiSound? _stronger(UiSound? a, UiSound? b) {
    int rank(UiSound? s) => switch (s) {
          UiSound.toggleOn || UiSound.toggleOff => 3,
          UiSound.select => 2,
          UiSound.tap => 1,
          _ => 0,
        };
    return rank(b) > rank(a) ? b : a;
  }

  /// The most particular thing a row read out as one says it is (a tab's
  /// "selected" sits beside its label; a setting's switch at its end).
  static UiSound? _within(RenderObject group) {
    UiSound? found;
    void visit(RenderObject child) {
      if (child is SemanticsAnnotationsMixin) found = _stronger(found, _kind(child.properties));
      child.visitChildren(visit);
    }

    group.visitChildren(visit);
    return found;
  }

  @override
  State<TapSounds> createState() => _TapSoundsState();
}

class _TapSoundsState extends State<TapSounds> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  /// A key pressed is theirs too (Enter in a search, say): what it loads may sound.
  bool _key(KeyEvent event) {
    if (event is KeyDownEvent) UiSounds.touched();
    return false;
  }

  /// Each finger (or the mouse) that went down on something pressable: where,
  /// when, and its sound.
  final _pressing = <int, (Offset, Duration, UiSound)>{};

  /// Held this long it's a long press, not a tap.
  static const _longest = kLongPressTimeout;

  void _down(PointerDownEvent event) {
    UiSounds.touched();
    if (!UiSounds.on.value || event.buttons & kPrimaryButton == 0) return;
    final sound = TapSounds.soundAt(event.position, event.viewId);
    if (sound != null) _pressing[event.pointer] = (event.position, event.timeStamp, sound);
  }

  void _up(PointerUpEvent event) {
    final down = _pressing.remove(event.pointer);
    if (down == null) return;
    final (at, since, sound) = down;
    final slop = event.kind == PointerDeviceKind.mouse ? kPrecisePointerHitSlop : kTouchSlop;
    if ((event.position - at).distance <= slop && event.timeStamp - since <= _longest) UiSounds.play(sound);
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: (event) => _pressing.remove(event.pointer),
        child: widget.child,
      );
}

/// Plays [sound] once, when [child] first shows: a bar at the foot of the
/// page as it arrives (a queued one when its turn comes).
class PlaySound extends StatefulWidget {
  final UiSound sound;
  final Widget child;

  const PlaySound(this.sound, {super.key, required this.child});

  @override
  State<PlaySound> createState() => _PlaySoundState();
}

class _PlaySoundState extends State<PlaySound> {
  @override
  void initState() {
    super.initState();
    UiSounds.play(widget.sound);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
