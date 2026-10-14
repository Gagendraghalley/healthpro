// 'Continue with Google' on the website: Google's own button, from
// google_sign_in_web, which builds for browsers only. Elsewhere (the phones,
// and tests) a stand-in that is never shown.
export 'web_google_button_stub.dart' if (dart.library.js_interop) 'web_google_button_web.dart';
