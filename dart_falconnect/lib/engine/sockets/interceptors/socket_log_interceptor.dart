import 'package:dart_falconnect/src/engine/https/interceptors/log_redaction.dart';
import 'package:dart_falconnect/src/src.dart';

/// [SocketInterceptor] that logs socket requests, responses, and errors.
///
/// Output is ANSI-coloured when `ansiColorDisabled` is `false`, which this
/// class never writes, and long payloads are split across multiple print
/// calls to avoid platform log-length limits. Logging is a no-op when
/// [enabled] is `false`.
///
/// The URL prints with the values of [redactQueryParameters] replaced. A
/// JSON object or array frame prints with the values of keys named in that
/// set replaced, at any depth; any other frame prints its length only.
class SocketLogInterceptor extends SocketInterceptor {
  /// Creates a [SocketLogInterceptor].
  ///
  /// Pass `enabled: false` to silence all output. Use [logPrint] to redirect
  /// output to a custom sink instead of `print`.
  new({
    this.enabled = true,
    this.requestBody = true,
    this.responseBody = true,
    this.error = true,
    this.redactQueryParameters = defaultRedactedQueryParameters,
    this.logPrint = _logPrintLong,
  });

  final AnsiPen _title = AnsiPen()..white(bold: true);
  final AnsiPen _error = AnsiPen()..red(bold: true);
  final AnsiPen _json = AnsiPen()..green(bold: true);

  /// Whether logging is active. Set to `false` to suppress all output.
  bool enabled;

  /// Print request data
  bool requestBody;

  /// Print [SocketResponse.data]
  bool responseBody;

  /// Print error message
  bool error;

  /// Query parameter names and JSON keys whose values print as `REDACTED`,
  /// compared ignoring case.
  Set<String> redactQueryParameters;

  /// Callback used to emit each log line. Defaults to a chunked `print`.
  void Function(Object? object) logPrint;

  @override
  Future<void> onRequest(SocketOptions options) async {
    if (enabled) {
      logPrint(_title('*** Socket Request ***'));
      _printKV('URL', _url(options.uri));
      _printKV('Protocol', options.protocol);

      if (requestBody) {
        logPrint(_json('Body Data:'));
        _printAll(_json(_frame(options.data)));
      }
      logPrint('');
    }
  }

  @override
  Future<void> onResponse(SocketResponse response) async {
    if (enabled) {
      logPrint(_title('*** Socket Response ***'));
      _printResponse(response);
    }
  }

  @override
  Future<void> onError(SocketClientException err, SocketOptions options) async {
    if (enabled && error) {
      logPrint(_error('*** Socket Error ***'));
      _printKV('URL', _url(options.uri));
      _printKV('Message', _scrub(err.message, options.uri));
      _printKV('Exception', _scrub(err.exception?.toString(), options.uri));
      _printKV('StackTrace', err.stackTrace);
      final response = err.response;
      if (response != null) {
        _printResponse(response);
      }
      logPrint('');
    }
  }

  void _printResponse(SocketResponse response) {
    _printKV('URL', _url(response.requestOptions.uri));
    _printKV('Protocol', response.requestOptions.protocol);
    if (responseBody) {
      logPrint(_json('Response Text:'));
      _printAll(_json(_frame(response.data)));
    }
    logPrint('');
  }

  void _printKV(String key, Object? v) {
    if (v != null) {
      logPrint('$key: $v');
    }
  }

  void _printAll(Object msg) {
    msg.toString().split('\n').forEach(logPrint);
  }

  String _url(String uri) {
    final parsed = Uri.tryParse(uri);
    return parsed == null
        ? redactedValue
        : redactUrl(parsed, redactQueryParameters);
  }

  /// [text] without the values of the redacted query parameters and the
  /// user info of [uri], which dart:io puts in its error messages.
  String? _scrub(String? text, String uri) {
    final parsed = Uri.tryParse(uri);
    if (text == null || parsed == null) return text;
    final secrets = [
      if (parsed.userInfo.isNotEmpty) parsed.userInfo,
      for (final MapEntry(key: name, value: values)
          in parsed.queryParametersAll.entries)
        if (matchesName(name, redactQueryParameters)) ...values,
    ];
    var scrubbed = text;
    for (final secret in secrets.where((secret) => secret.isNotEmpty)) {
      scrubbed = scrubbed
          .replaceAll(secret, redactedValue)
          .replaceAll(Uri.encodeQueryComponent(secret), redactedValue);
    }
    return scrubbed;
  }

  String _frame(String? data) {
    if (data == null) return 'null';
    final Object? decoded;
    try {
      decoded = jsonDecode(data);
    } on FormatException {
      return '[${data.length} characters]';
    }
    if (decoded is! Map<String, Object?> && decoded is! List<Object?>) {
      return '[${data.length} characters]';
    }
    return const JsonEncoder.withIndent('  ').convert(_redact(decoded));
  }

  Object? _redact(Object? value) => switch (value) {
    Map<String, Object?>() => {
      for (final MapEntry(key: name, value: item) in value.entries)
        name: matchesName(name, redactQueryParameters)
            ? redactedValue
            : _redact(item),
    },
    List<Object?>() => [for (final item in value) _redact(item)],
    _ => value,
  };

  static Future<void> _logPrintLong(Object? object) async {
    const defaultPrintLength = 1020;
    if (object == null || object.toString().length <= defaultPrintLength) {
      // Intentional logging for socket diagnostics.
      // ignore: avoid_print
      print(object);
    } else {
      final log = object.toString();
      var start = 0;
      var endIndex = defaultPrintLength;
      final logLength = log.length;
      var tmpLogLength = log.length;
      while (endIndex < logLength) {
        // Intentional logging for socket diagnostics.
        // ignore: avoid_print
        print(log.substring(start, endIndex));
        endIndex += defaultPrintLength;
        start += defaultPrintLength;
        tmpLogLength -= defaultPrintLength;
      }
      if (tmpLogLength > 0) {
        // Intentional logging for socket diagnostics.
        // ignore: avoid_print
        print(log.substring(start, logLength));
      }
    }
  }
}
