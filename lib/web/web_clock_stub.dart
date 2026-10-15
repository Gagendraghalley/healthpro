/// The phones and tests: no loader to keep time with, so from the first call.
final _since = Stopwatch()..start();

double loaderSeconds() => _since.elapsedMicroseconds / Duration.microsecondsPerSecond;
