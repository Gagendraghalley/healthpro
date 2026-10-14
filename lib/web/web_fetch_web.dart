import 'dart:js_interop';
import 'dart:typed_data';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url);

extension type _Response._(JSObject _) implements JSObject {
  external bool get ok;
  external int get status;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

/// The file at [path], relative to the page's base address (so it follows
/// `--base-href`), as the browser fetches it: from its cache once it has it.
Future<ByteData> fetchBytes(String path) async {
  final response = await _fetch(path.toJS).toDart;
  if (!response.ok) throw StateError('$path: ${response.status}');
  final buffer = await response.arrayBuffer().toDart;
  return buffer.toDart.asByteData();
}
