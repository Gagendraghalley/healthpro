import 'dart:js_interop';

@JS('window.open')
external _Window? _open(String url, String target);

extension type _Window._(JSObject _) implements JSObject {
  external _Document get document;
  external void focus();
  external void print();
}

extension type _Document._(JSObject _) implements JSObject {
  external void open();
  external void write(String html);
  external void close();
}

/// Prints a page of HTML (a receipt) from the browser: it opens in a new
/// window, with the browser's print dialog over it once the page has loaded
/// (its logo too; at most 1.5 s later if something never loads).
abstract final class PagePrinter {
  static bool get available => true;

  static const _printOnLoad = '<script>(function () {'
      ' var done = false;'
      ' function go() { if (done) return; done = true; window.focus(); window.print(); }'
      ' if (document.readyState === "complete") setTimeout(go, 0); else window.addEventListener("load", go);'
      ' setTimeout(go, 1500);'
      '})();</script>';

  static void printHtml(String html) {
    final window = _open('', '_blank');
    if (window == null) throw StateError('Allow pop-ups for this site, then print again.');
    final page = html.contains('</body>') ? html.replaceFirst('</body>', '$_printOnLoad</body>') : '$html$_printOnLoad';
    window.document
      ..open()
      ..write(page)
      ..close();
    window.focus();
  }
}
