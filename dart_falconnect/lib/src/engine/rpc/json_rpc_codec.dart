import 'package:dart_falmodel/dart_falmodel.dart';

const _defaultVersion = '2.0';
const _noResponseMessage = 'The server sent no answer for this request id.';
const _undecodableMessage = 'The answer for this request could not be decoded.';

/// Receives a decode anomaly together with the stack that raised it.
typedef JsonRpcDecodeLog = void Function(Object error, StackTrace stackTrace);

/// Returns the wire object for [request], with `id` and `params` omitted
/// when null.
Map<String, Object?> encode(JsonRpcRequest request) => {
  'jsonrpc': request.jsonrpc,
  if (request.id != null) 'id': request.id,
  'method': request.method,
  if (request.params != null) 'params': request.params,
};

/// Returns [id] when it is an `int` or a `String`, else throws
/// [ArgumentError].
Object requireValidId(Object id) => switch (id) {
  int() || String() => id,
  _ => throw ArgumentError.value(id, 'id', 'must be an int or a String'),
};

/// Returns the `error` or `errors` member of a response, or null.
Object? errorOf(Map<String, dynamic> response) =>
    response['error'] ?? response['errors'];

/// Decodes the singular `error` object or the plural `errors` list.
List<JsonRpcError> decodeErrors(Object error) => switch (error) {
  final List<Object?> list => [
    for (final e in list) JsonRpcError.fromJson(e! as Map<String, dynamic>),
  ],
  _ => [JsonRpcError.fromJson(error as Map<String, dynamic>)],
};

/// Pairs [body] with [sent] and returns one item per sent request, in the
/// order sent.
///
/// An item the server answered badly, or not at all, becomes a failure
/// with category `UNKNOWN`; it never fails the other items. An answer that
/// matches no pending request is dropped and reported to [log]. An item
/// without its own `jsonrpc` uses [jsonrpc] in the failures made for it.
List<BatchJsonRpcItem<dynamic>> decodeBatch(
  List<BatchJsonRpcBody<dynamic>> sent,
  Object? body,
  JsonRpcDecodeLog? log, {
  String jsonrpc = _defaultVersion,
}) {
  final answers = switch (body) {
    final List<Object?> list => list,
    final Map<String, dynamic> map when errorOf(map) != null => [map],
    _ => null,
  };
  if (answers == null) {
    log?.call(
      FormatException(
        'JSON-RPC batch body is not a list of answers: ${body.runtimeType}',
      ),
      StackTrace.current,
    );
  }
  final pending = {for (final request in sent) '${request.id}': request};
  final decoded = <String, BatchJsonRpcItem<JsonRpcResult>>{};
  Object? sharedError;

  for (final answer in answers ?? const <Object?>[]) {
    if (answer is! Map<String, dynamic>) {
      log?.call(
        FormatException(
          'JSON-RPC batch answer is not an object: ${answer.runtimeType}',
        ),
        StackTrace.current,
      );
      continue;
    }
    final id = answer['id'];
    final error = errorOf(answer);
    if (id != null) {
      final request = pending.remove('$id');
      if (request == null) {
        log?.call(
          StateError('JSON-RPC batch answer $id matches no pending request'),
          StackTrace.current,
        );
      } else {
        decoded['$id'] = _decodeItem(
          request,
          request.jsonrpc ?? jsonrpc,
          answer,
          log,
        );
      }
    } else if (error != null) {
      sharedError ??= error;
    } else {
      log?.call(
        FormatException(
          'JSON-RPC batch answer has no id (keys: ${answer.keys.join(', ')})',
        ),
        StackTrace.current,
      );
    }
  }

  BatchJsonRpcItem<JsonRpcResult> unanswered(
    BatchJsonRpcBody<dynamic> request,
  ) {
    if (sharedError != null) {
      return _decodeItem(request, request.jsonrpc ?? jsonrpc, {
        'id': request.id,
        'error': sharedError,
      }, log);
    }
    return answers == null
        ? _failure(
            request.jsonrpc ?? jsonrpc,
            request,
            JsonRpcError.undecodableResponseCode,
            _undecodableMessage,
          )
        : _failure(
            request.jsonrpc ?? jsonrpc,
            request,
            JsonRpcError.noResponseCode,
            _noResponseMessage,
          );
  }

  return [
    for (final request in sent) decoded['${request.id}'] ?? unanswered(request),
  ];
}

BatchJsonRpcItem<JsonRpcResult> _decodeItem(
  BatchJsonRpcBody<dynamic> request,
  String defaultVersion,
  Map<String, dynamic> answer,
  JsonRpcDecodeLog? log,
) {
  final version = answer['jsonrpc'] is String
      ? answer['jsonrpc'] as String
      : defaultVersion;
  try {
    final error = errorOf(answer);
    if (error != null) {
      return BatchJsonRpcFailure(
        JsonRpcErrorResponse(
          jsonrpc: version,
          id: request.id,
          errors: decodeErrors(error),
        ),
      );
    }
    final result = answer['result'];
    final fromResultJson = request.fromResultJson;
    if (result is! Map<String, dynamic> || fromResultJson == null) {
      throw StateError(
        'JSON-RPC batch answer ${request.id} has no decodable result',
      );
    }
    return BatchJsonRpcSuccess(
      JsonRpcResponse(
        jsonrpc: version,
        id: answer['id'],
        result: fromResultJson(result) as JsonRpcResult,
      ),
    );
  } on Object catch (e, s) {
    log?.call(e, s);
    return _failure(
      defaultVersion,
      request,
      JsonRpcError.undecodableResponseCode,
      _undecodableMessage,
    );
  }
}

BatchJsonRpcFailure<JsonRpcResult> _failure(
  String version,
  BatchJsonRpcBody<dynamic> request,
  String code,
  String message,
) => BatchJsonRpcFailure(
  JsonRpcErrorResponse.single(
    jsonrpc: version,
    id: request.id,
    error: JsonRpcError(
      category: JsonRpcErrorCategory.UNKNOWN,
      code: code,
      developerMessage: message,
    ),
  ),
);
