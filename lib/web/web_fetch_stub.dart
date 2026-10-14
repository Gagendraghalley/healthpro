import 'dart:typed_data';

/// The phones and tests: there's no website to fetch [path] from.
Future<ByteData> fetchBytes(String path) => Future.error(UnsupportedError('Website only'));
