import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'ui_sounds.dart';

/// Marks a wait for data for the loading sounds: a loader (HealthProLoader,
/// LoadingSkeleton, the splash's bar) while it shows, and AsyncValueView
/// while its data loads or loads again ([waiting]).
///
/// Once the page has waited a moment: a soft rising breath (UiSound.loading)
/// for a first load (opening a page, the app starting), a soft swish
/// (UiSound.refresh) when it's only data already showing loading again. When
/// the last wait ends, a soft bubble (UiSound.loaded) as the data shows. All
/// the waits on a page are one: one sound as it starts, one as it ends. Quiet:
/// a quick load; a reload they didn't ask for (no touch or key just before);
/// a reload just after a save, check-in or sale (its own sound said it); a
/// load that fails has the error's sound instead (AsyncValueView).
class LoadingSound extends StatefulWidget {
  final Widget child;

  /// Whether it's waiting now.
  final bool waiting;

  /// Loading again what's already on the page (or failed to), not loading it
  /// for the first time.
  final bool reload;

  const LoadingSound({super.key, required this.child, this.waiting = true, this.reload = false});

  /// Shorter than this, a load makes no sound.
  static const moment = Duration(milliseconds: 150);

  /// A reload this soon after a touch or key is theirs.
  static const _asked = Duration(seconds: 2);

  static int _showing = 0;
  static bool _onlyReloads = true;
  static bool _heard = false;
  static Timer? _wait;

  static void _began({required bool reload}) {
    _onlyReloads = _showing == 0 ? reload : _onlyReloads && reload;
    if (_showing++ > 0 || _heard) return;
    _wait = Timer(moment, () {
      _wait = null;
      if (UiSounds.outcomeWithin(const Duration(milliseconds: 1500))) return;
      _heard = true;
      UiSounds.play(_onlyReloads ? UiSound.refresh : UiSound.loading);
    });
  }

  static void _ended() {
    if (--_showing > 0) return;
    _wait?.cancel();
    _wait = null;
    if (!_heard) return;
    // After the frame: a wait that gives way to another isn't the end of it.
    void settle() {
      if (_showing > 0 || !_heard) return;
      _heard = false;
      if (!UiSounds.outcomeWithin(const Duration(milliseconds: 600))) UiSounds.play(UiSound.loaded);
    }

    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      scheduleMicrotask(settle);
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) => settle());
    }
  }

  /// Forgets any wait (between tests).
  @visibleForTesting
  static void debugReset() {
    _wait?.cancel();
    _wait = null;
    _showing = 0;
    _onlyReloads = true;
    _heard = false;
  }

  @override
  State<LoadingSound> createState() => _LoadingSoundState();
}

class _LoadingSoundState extends State<LoadingSound> {
  /// Whether this wait counts: a first load always, a reload when they asked
  /// for it; not a loader shown for a wait already counted round it (an
  /// AsyncValueView's skeleton, which also lingers as it fades out).
  bool _counted = false;

  void _start() {
    final outer = context.findAncestorStateOfType<_LoadingSoundState>();
    _counted = !(outer?.widget.waiting ?? false) && (!widget.reload || UiSounds.touchedWithin(LoadingSound._asked));
    if (_counted) LoadingSound._began(reload: widget.reload);
  }

  void _stop() {
    if (_counted) LoadingSound._ended();
    _counted = false;
  }

  @override
  void initState() {
    super.initState();
    if (widget.waiting) _start();
  }

  @override
  void didUpdateWidget(LoadingSound old) {
    super.didUpdateWidget(old);
    if (widget.waiting && !old.waiting) _start();
    if (!widget.waiting && old.waiting) _stop();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
