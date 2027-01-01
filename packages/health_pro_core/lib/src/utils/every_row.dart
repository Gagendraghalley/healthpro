import 'dart:math' as math;

/// The most rows a list reads, to show ten at a time.
const maxListRows = 10000;

/// The most the server sends in one answer (max_rows), whatever a query's
/// limit says.
const _batch = 1000;

/// No end: more rows than any list has. Written out, as `1 << 40` is 0 in a
/// browser (its shifts are 32-bit), which read nothing.
const _noEnd = 1000000000;

/// Every row a query has, [most] of them at most: [page] reads the rows from
/// `from` to `to` (both counted), for `.range(from, to)`. Its order must end
/// with something no two rows share (the id), or a row could come twice.
Future<List<Map<String, dynamic>>> everyRow(Future<List<Map<String, dynamic>>> Function(int from, int to) page, {int? most}) async {
  final end = most ?? _noEnd;
  Future<List<Map<String, dynamic>>> read(int from) => page(from, math.min(from + _batch, end) - 1);
  final all = [...await read(0)];
  // A short list is one request; a long one then comes four at a time.
  var full = all.length == _batch;
  for (var from = _batch; full && from < end; from += 4 * _batch) {
    final parts = await Future.wait([for (var n = 0; n < 4; n++) if (from + n * _batch < end) read(from + n * _batch)]);
    for (final part in parts) {
      all.addAll(part);
      full = full && part.length == _batch;
    }
  }
  return all;
}
