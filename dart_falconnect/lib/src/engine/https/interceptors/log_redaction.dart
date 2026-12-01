import 'dart:convert';

/// Key in `RequestOptions.extra` holding the start time of the attempt,
/// shared by both HTTP logs.
const String logStartKey = 'dart_falconnect.log.start';

/// Value printed in place of a redacted header, query value, or user info.
const String redactedValue = 'REDACTED';

/// Whether [name] is in [names], ignoring case on both sides.
bool matchesName(String name, Set<String> names) {
  final lower = name.toLowerCase();
  return names.any((listed) => listed.toLowerCase() == lower);
}

/// Returns [uri] as a string with its user info and the values of the query
/// parameters named in [queryParameters] replaced by [redactedValue].
///
/// Other parameters keep their order and their encoding.
String redactUrl(Uri uri, Set<String> queryParameters) {
  if (uri.userInfo.isEmpty && (!uri.hasQuery || queryParameters.isEmpty)) {
    return uri.toString();
  }
  return uri
      .replace(
        userInfo: uri.userInfo.isEmpty ? null : '$redactedValue:$redactedValue',
        query: uri.hasQuery ? _redactQuery(uri.query, queryParameters) : null,
      )
      .toString();
}

/// A header value as the list of strings the semantic conventions require;
/// null has no value.
List<String> headerValues(Object? value) => switch (value) {
  null => const [],
  Iterable<Object?>() => [for (final item in value) '$item'],
  _ => ['$value'],
};

/// The logged value of header [name]: `["REDACTED"]` when [name] is in
/// [redactHeaders], else [headerValues] of [value].
List<String> logHeader(String name, Object? value, Set<String> redactHeaders) =>
    matchesName(name, redactHeaders)
    ? const [redactedValue]
    : headerValues(value);

/// Line the pretty log prints after a body it cut at `maxBodyBytes`.
const String truncatedMarker = '[truncated]';

/// Cuts [text] to at most [maxBytes] UTF-8 bytes at the last whole
/// character, and reports whether anything was cut.
///
/// Encodes at most `maxBytes + 1` code units: UTF-8 spends at least one
/// byte on each, so the rest never fits.
({String text, bool truncated}) truncateUtf8(String text, int maxBytes) {
  // UTF-8 spends at most three bytes on a code unit.
  if (text.length <= maxBytes ~/ 3) {
    return (text: text, truncated: false);
  }
  final head = text.length <= maxBytes + 1
      ? text
      : text.substring(0, maxBytes + 1);
  final bytes = utf8.encode(head);
  if (bytes.length <= maxBytes) {
    return (text: text, truncated: false);
  }
  var end = maxBytes;
  // A byte of the form 10xxxxxx continues the character before it.
  while (end > 0 && bytes[end] & 0xC0 == 0x80) {
    end--;
  }
  return (text: utf8.decode(bytes.sublist(0, end)), truncated: true);
}

/// Encodes [data] as JSON, indented by [indent] when given, and stops once
/// the text passes [maxLength] code units, so a huge body costs no more
/// than its head.
///
/// The result is longer than [maxLength] exactly when the JSON is. Throws
/// what `jsonEncode` throws for a value with no JSON form.
String encodeJsonHead(Object? data, int maxLength, {String? indent}) {
  final head = StringBuffer();
  try {
    JsonEncoder.withIndent(indent)
        .startChunkedConversion(_HeadSink(head, maxLength))
      ..add(data)
      ..close();
  } on Object catch (error) {
    // The encoder wraps the sink's stop once for each toJson call running.
    Object? cause = error;
    while (cause is JsonUnsupportedObjectError) {
      cause = cause.cause;
    }
    if (cause is! _HeadFull) rethrow;
  }
  return head.toString();
}

class _HeadFull implements Exception {
  const new();
}

class _HeadSink implements Sink<String> {
  new(this._head, this._maxLength);

  final StringBuffer _head;
  final int _maxLength;

  @override
  void add(String chunk) {
    final room = _maxLength + 1 - _head.length;
    if (chunk.length < room) {
      _head.write(chunk);
      return;
    }
    _head.write(chunk.substring(0, room));
    throw const _HeadFull();
  }

  @override
  void close() {}
}

String _redactQuery(String query, Set<String> names) => query
    .split('&')
    .map((pair) {
      final equals = pair.indexOf('=');
      final rawName = equals < 0 ? pair : pair.substring(0, equals);
      return matchesName(Uri.decodeQueryComponent(rawName), names)
          ? '$rawName=$redactedValue'
          : pair;
    })
    .join('&');
