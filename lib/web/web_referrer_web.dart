import 'dart:js_interop';

@JS('document.referrer')
external String get _referrer;

/// The address of the page that linked here ('' when none said).
String? documentReferrer() => _referrer;
