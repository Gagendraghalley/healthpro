// Makes Health Pro's own sounds (assets/sounds/*.wav, UiSound): drawn here
// note by note, so there is no one else's recording and no licence.
//
//   cd packages/health_pro_core && dart run tool/ui_sounds.dart
//
// Each is a few struck notes (a marimba, a bell, a coin), a small room around
// the longer ones, and a soft fade: 32 kHz, mono, 16-bit. The loudness of each
// is set here (peak), so the app plays them all at full volume.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const _rate = 32000;
final _noise = Random(7);

/// A partial of a note: its pitch (times the note's), loudness, and how fast
/// it dies away (seconds to fall to about a third).
typedef _Partial = (double ratio, double amp, double decay);

/// Warm and woody: a strong fundamental, a quick fourth-ish overtone.
const List<_Partial> _marimba = [(1, 1, 0.22), (3.93, 0.10, 0.05), (9.0, 0.02, 0.015)];

/// Clear glass bell: whole overtones that ring a while.
const List<_Partial> _bell = [(1, 1, 0.40), (2.0, 0.16, 0.18), (3.0, 0.05, 0.10), (5.04, 0.015, 0.05)];

/// A small coin: bright, slightly out-of-tune overtones.
const List<_Partial> _coin = [(1, 1, 0.30), (2.76, 0.18, 0.10), (5.40, 0.05, 0.04)];

void main() {
  final out = Directory('assets/sounds')..createSync(recursive: true);
  final sounds = <String, List<double>>{
    'tap': _tap(),
    'toggle_on': _toggle(on: true),
    'toggle_off': _toggle(on: false),
    'select': _select(),
    'loading': _loading(),
    'refresh': _refresh(),
    'loaded': _loaded(),
    'success': _success(),
    'error': _error(),
    'check_in': _checkIn(),
    'refused': _refused(),
    'sale': _sale(),
    'notify': _notify(),
  };
  for (final MapEntry(key: name, value: samples) in sounds.entries) {
    final file = File('${out.path}/$name.wav')..writeAsBytesSync(_wav(samples));
    stdout.writeln('${file.path}  ${(samples.length / _rate * 1000).round()} ms  ${file.lengthSync()} bytes');
  }
}

/// A button pressed: a short, soft wooden tick, quiet under the finger.
List<double> _tap() {
  final s = _silence(0.05);
  _mix(s, _note(620, 0.05, _tick(0.013), attack: 0.0015));
  _mix(s, _click(0.003, 0.0006), gain: 0.12);
  return _finish(_lowPass(s, 3500), peak: 0.08);
}

/// The tap's wood, dying away over [decay].
List<_Partial> _tick(double decay) => [(1, 0.7, decay), (2.03, 0.45, decay * 0.6), (4.1, 0.15, decay * 0.3)];

/// A switch or tick box: a latch, two tiny ticks stepping up for on, down for off.
List<double> _toggle({required bool on}) {
  final (first, second) = on ? (760.0, 1080.0) : (1080.0, 760.0);
  final s = _silence(0.07);
  _mix(s, _note(first, 0.03, _tick(0.007), attack: 0.0012), gain: 0.75);
  _mix(s, _note(second, 0.04, _tick(0.008), attack: 0.0012), at: 0.03);
  _mix(s, _click(0.002, 0.0005), gain: 0.06);
  return _finish(_lowPass(s, 3200), peak: on ? 0.09 : 0.08);
}

/// A tab, menu row, list row or chip picked: a soft round pop, its pitch dropping.
List<double> _select() {
  final s = _silence(0.06);
  _mix(s, _glide(1250, 640, 0.022, 0.06, decay: 0.018));
  _mix(s, _glide(2500, 1280, 0.022, 0.03, decay: 0.006), gain: 0.08);
  return _finish(_lowPass(s, 3000), peak: 0.085);
}

/// A loader on the page: a soft breath rising under a note that lifts, "on its way".
List<double> _loading() {
  final s = _silence(0.4);
  _mix(s, _sweep(0.38, 600, 2200), gain: 0.5);
  _mix(s, _swell(_glide(520, 780, 0.3, 0.38, decay: 10)), gain: 0.35);
  return _finish(_room(_lowPass(s, 3000), wet: 0.12, tail: 0.25), peak: 0.06);
}

/// What's on the page loading again: a soft swish falling, then a small lift,
/// "once more". Quicker than the first load's breath.
List<double> _refresh() {
  final s = _silence(0.3);
  _mix(s, _sweep(0.16, 2200, 800), gain: 0.5);
  _mix(s, _swell(_glide(700, 1000, 0.05, 0.08, decay: 10)), at: 0.13, gain: 0.3);
  return _finish(_room(_lowPass(s, 3000), wet: 0.12, tail: 0.2), peak: 0.06);
}

/// The data in place of the loader: a soft bubble rising and a small bell above it.
List<double> _loaded() {
  final s = _silence(0.4);
  _mix(s, _glide(600, 900, 0.05, 0.2, decay: 0.05, attack: 0.008));
  _mix(s, _note(1760, 0.3, [(1, 1, 0.12), (2.0, 0.2, 0.05)], detune: 1.5), at: 0.045, gain: 0.45);
  return _finish(_room(_lowPass(s, 3500), wet: 0.10, tail: 0.25), peak: 0.08);
}

/// Saved, done: two marimba notes up a fifth (G5, D6).
List<double> _success() {
  final s = _silence(0.6);
  _mix(s, _note(783.99, 0.5, _marimba));
  _mix(s, _note(1174.66, 0.5, [for (final (r, a, d) in _marimba) (r, a, d * 1.3)]), at: 0.075, gain: 0.9);
  return _finish(_room(_lowPass(s, 4000), wet: 0.10), peak: 0.26);
}

/// Something went wrong: two soft, round notes falling a third (A4, F4).
List<double> _error() {
  const round = <_Partial>[(1, 1, 0.12), (2, 0.25, 0.06), (3, 0.10, 0.04)];
  final s = _silence(0.45);
  _mix(s, _note(440, 0.3, round));
  _mix(s, _note(349.23, 0.34, [for (final (r, a, d) in round) (r, a, d * 1.4)]), at: 0.11);
  return _finish(_room(_lowPass(s, 1800), wet: 0.08), peak: 0.24);
}

/// A member let in at the front desk: a bright bell climbing G5, C6, E6, the
/// last one left ringing, so it's heard across the room.
List<double> _checkIn() {
  final s = _silence(0.95);
  _mix(s, _note(783.99, 0.4, [for (final (r, a, d) in _bell) (r, a, d * 0.5)], detune: 1.5), gain: 0.75);
  _mix(s, _note(1046.5, 0.4, [for (final (r, a, d) in _bell) (r, a, d * 0.5)], detune: 1.5), at: 0.07, gain: 0.8);
  _mix(s, _note(1318.51, 0.85, [for (final (r, a, d) in _bell) (r, a, d * 1.1)], detune: 1.5), at: 0.14);
  return _finish(_room(_lowPass(s, 4500), wet: 0.14), peak: 0.34);
}

/// Not let in (package ended, not a member here): a low "uh-uh", two short
/// buzzes, clearly not the welcome.
List<double> _refused() {
  const buzz = <_Partial>[(1, 1, 0.09), (3, 0.30, 0.05), (5, 0.12, 0.03)];
  final s = _silence(0.5);
  _mix(s, _note(311.13, 0.2, buzz, hold: 0.06));
  _mix(s, _note(277.18, 0.26, buzz, hold: 0.08), at: 0.16);
  return _finish(_room(_lowPass(s, 2000), wet: 0.06), peak: 0.20);
}

/// A sale at the counter: the drawer's short "ch", then two coins (C7, E7).
List<double> _sale() {
  final s = _silence(0.8);
  _mix(s, _lowPass(_highPass(_click(0.035, 0.012), 2500), 5000), gain: 0.2);
  _mix(s, _note(2093.0, 0.25, [for (final (r, a, d) in _coin) (r, a, d * 0.4)], detune: 4), at: 0.02, gain: 0.55);
  _mix(s, _note(2637.02, 0.7, _coin, detune: 5), at: 0.11, gain: 0.8);
  return _finish(_room(_lowPass(s, 5000), wet: 0.15), peak: 0.22);
}

/// Something new for them: a soft glass "ding-dong" (E6, C6), longer than the rest.
List<double> _notify() {
  final s = _silence(1.05);
  _mix(s, _note(1318.51, 0.6, _bell, detune: 1.2));
  _mix(s, _note(1046.5, 0.85, [for (final (r, a, d) in _bell) (r, a, d * 1.4)], detune: 1.2), at: 0.16, gain: 0.95);
  return _finish(_room(_lowPass(s, 4500), wet: 0.15), peak: 0.26);
}

List<double> _silence(double seconds) => List.filled((seconds * _rate).round(), 0.0);

/// Adds [part] into [into], starting [at] seconds in.
void _mix(List<double> into, List<double> part, {double at = 0, double gain = 1}) {
  final start = (at * _rate).round();
  for (var i = 0; i < part.length && start + i < into.length; i++) {
    into[start + i] += part[i] * gain;
  }
}

/// One struck note: each partial a sine that swells in over [attack], holds
/// for [hold], then dies away. [detune] adds a twin a few hertz off, for shimmer.
List<double> _note(double freq, double seconds, List<_Partial> partials,
    {double attack = 0.008, double hold = 0, double detune = 0}) {
  final out = _silence(seconds);
  for (final (ratio, amp, decay) in partials) {
    final f = freq * ratio;
    if (f > _rate * 0.45) continue;
    for (var i = 0; i < out.length; i++) {
      final t = i / _rate;
      final rise = t < attack ? 0.5 - 0.5 * cos(pi * t / attack) : 1.0;
      final env = rise * (t < hold ? 1.0 : exp(-(t - hold) / decay));
      var wave = sin(2 * pi * f * t);
      if (detune != 0) wave = 0.5 * (wave + sin(2 * pi * (f + detune * ratio) * t));
      out[i] += amp * env * wave;
    }
  }
  return out;
}

/// A sine whose pitch slides from [from] to [to] over [over] seconds, then
/// holds, dying away over [decay].
List<double> _glide(double from, double to, double over, double seconds, {required double decay, double attack = 0.001}) {
  final out = _silence(seconds);
  var phase = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / _rate;
    phase += 2 * pi * (t < over ? from * pow(to / from, t / over) : to) / _rate;
    final rise = t < attack ? 0.5 - 0.5 * cos(pi * t / attack) : 1.0;
    out[i] = rise * exp(-t / decay) * sin(phase);
  }
  return out;
}

/// Swells in and out again over its whole length.
List<double> _swell(List<double> x) => [for (var i = 0; i < x.length; i++) x[i] * pow(sin(pi * i / x.length), 2)];

/// Breath: noise through a narrow band that rises from [from] to [to] hertz,
/// swelling in and out.
List<double> _sweep(double seconds, double from, double to) {
  final out = _silence(seconds);
  var low = 0.0;
  var band = 0.0;
  for (var i = 0; i < out.length; i++) {
    final f = 2 * sin(pi * from * pow(to / from, i / out.length) / _rate);
    final high = (_noise.nextDouble() * 2 - 1) - low - 0.5 * band;
    band += f * high;
    low += f * band;
    out[i] = band;
  }
  return _swell(out);
}

/// A burst of noise dying away over [decay]: the edge of a tap, a drawer.
List<double> _click(double seconds, double decay) {
  final out = _silence(seconds);
  for (var i = 0; i < out.length; i++) {
    out[i] = (_noise.nextDouble() * 2 - 1) * exp(-(i / _rate) / decay);
  }
  return out;
}

List<double> _lowPass(List<double> x, double cutoff) {
  final a = 1 - exp(-2 * pi * cutoff / _rate);
  var y = 0.0;
  return [for (final v in x) y += a * (v - y)];
}

List<double> _highPass(List<double> x, double cutoff) {
  final low = _lowPass(x, cutoff);
  return [for (var i = 0; i < x.length; i++) x[i] - low[i]];
}

/// A small room (four damped echoes, two diffusers), mixed in at [wet]; the
/// sound grows by its tail.
List<double> _room(List<double> x, {double wet = 0.12, double tail = 0.45}) {
  final n = x.length + (tail * _rate).round();
  final dry = [...x, ...List.filled(n - x.length, 0.0)];
  final echo = List.filled(n, 0.0);
  for (final delay in const [0.0297, 0.0371, 0.0411, 0.0437]) {
    final buffer = List.filled((delay * _rate).round(), 0.0);
    var at = 0;
    var damped = 0.0;
    for (var i = 0; i < n; i++) {
      final y = buffer[at];
      damped = y * 0.7 + damped * 0.3;
      buffer[at] = dry[i] + damped * 0.62;
      at = (at + 1) % buffer.length;
      echo[i] += y / 4;
    }
  }
  for (final delay in const [0.005, 0.0017]) {
    final buffer = List.filled((delay * _rate).round(), 0.0);
    var at = 0;
    for (var i = 0; i < n; i++) {
      final input = echo[i];
      final y = -0.7 * input + buffer[at];
      buffer[at] = input + 0.7 * y;
      at = (at + 1) % buffer.length;
      echo[i] = y;
    }
  }
  return [for (var i = 0; i < n; i++) dry[i] + wet * echo[i]];
}

/// Cut where it has gone quiet, fade the last 20 ms, and scale so the
/// loudest moment is [peak].
List<double> _finish(List<double> x, {required double peak}) {
  final loudest = x.fold(0.0, (m, v) => max(m, v.abs()));
  var end = x.length;
  while (end > 1 && x[end - 1].abs() < loudest * 0.002) {
    end--;
  }
  final fade = min((0.02 * _rate).round(), end);
  return [
    for (var i = 0; i < end; i++) x[i] / loudest * peak * (i < end - fade ? 1.0 : 0.5 + 0.5 * cos(pi * (i - (end - fade)) / fade)),
  ];
}

/// A RIFF WAVE file: PCM, mono, 16-bit.
Uint8List _wav(List<double> samples) {
  final data = ByteData(44 + samples.length * 2);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, _rate, Endian.little);
  data.setUint32(28, _rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(44 + i * 2, (samples[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}
