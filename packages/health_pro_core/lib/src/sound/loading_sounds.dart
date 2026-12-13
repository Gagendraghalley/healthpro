import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'ui_sounds.dart';

/// Marks [child] as a loader (HealthProLoader, LoadingSkeleton) for the
/// loading sounds: a soft rising breath (UiSound.loading) once loaders have
/// shown a moment, and a soft bubble (UiSound.loaded) when the last of them
/// gives way to the page's data. All the loaders on a page are one wait: one
/// sound as it starts, one as it ends. A quick load stays silent; one that
/// fails has the error's sound instead (AsyncValueView).
class LoadingSound extends StatefulWidget {
  final Widget child;

  const LoadingSound({super.key, required this.child});

  /// Shorter than this, a load makes no sound.
  static const moment = Duration(milliseconds: 300);

  static int _showing = 0;
  static bool _heard = false;
  static Timer? _wait;

  static void _began() {
    if (_showing++ > 0 || _heard) return;
    _wait = Timer(moment, () {
      _wait = null;
      _heard = true;
      UiSounds.play(UiSound.loading);
    });
  }

  static void _ended() {
    if (--_showing > 0) return;
    _wait?.cancel();
    _wait = null;
    if (!_heard) return;
    // After the frame: a loader that gives way to another isn't the end of the wait.
    void settle() {
      if (_showing > 0 || !_heard) return;
      _heard = false;
      if (!UiSounds.playedWithin(UiSound.error, const Duration(milliseconds: 500))) UiSounds.play(UiSound.loaded);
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
    _heard = false;
  }

  @override
  State<LoadingSound> createState() => _LoadingSoundState();
}

class _LoadingSoundState extends State<LoadingSound> {
  @override
  void initState() {
    super.initState();
    LoadingSound._began();
  }

  @override
  void dispose() {
    LoadingSound._ended();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
