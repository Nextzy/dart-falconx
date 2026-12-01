// Ignore because is not necessary
// ignore_for_file: only_throw_errors

import 'package:dart_falconnect/src/engine/rpc/json_rpc_codec.dart';
import 'package:dart_falconnect/src/src.dart';

/// Abstract base class for JSON-RPC 2.0 services communicating over HTTP.
///
/// Subclass this to implement application-specific JSON-RPC endpoints.
/// Use [DefaultJsonRpcService] when no custom behaviour is needed.
abstract class JsonRpcService {
  /// Creates a [JsonRpcService] backed by [_dio].
  ///
  /// [baseUrl] is the root endpoint for all requests. [jsonrpc] is the
  /// protocol version string (e.g. `'2.0'`). [errorLogger] is optional.
  const new(
    this._dio, {
    required this.baseUrl,
    required this.jsonrpc,
    this.errorLogger,
  });

  final Dio _dio;

  /// Root URL prepended to every JSON-RPC request path.
  final String baseUrl;

  /// JSON-RPC protocol version string sent in every request body.
  final String jsonrpc;

  /// Optional logger invoked when request parsing or network errors occur.
  final ParseErrorLogger? errorLogger;

  static final _random = Random();

  /// Sends a JSON-RPC request and returns the typed response.
  ///
  /// [method] is the remote procedure name. [fromResultJson] deserializes the
  /// `result` field. [id] is an `int` or a `String`; a random `int` is sent
  /// when it is omitted; any other id type throws [ArgumentError]. Throws
  /// [JsonRpcErrorResponse] when the server
  /// returns an error object, and [StateError] when the `result` field is
  /// absent or the response `id` differs from the one sent. A server error
  /// with a null `id` is mapped to this request.
  Future<JsonRpcResponse<RESULT>> request<RESULT extends JsonRpcResult>({
    String? path,
    String? jsonrpc,
    required String method,
    Map<String, dynamic>? params,
    Object? id,
    String? mockId,
    required RESULT Function(Map<String, dynamic> json) fromResultJson,
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
  }) async {
    final sentId = requireValidId(id ?? _randomRequestId());
    final version = jsonrpc ?? this.jsonrpc;
    final body = encode(
      JsonRpcRequest(
        jsonrpc: version,
        method: method,
        params: params,
        id: sentId,
      ),
    );
    if (mockId != null) body['mock'] = mockId;
    final options = _setStreamType<JsonRpcResponse<RESULT>>(
      Options(method: 'POST', headers: headers, extra: extra)
          .compose(
            _dio.options,
            path ?? '',
            queryParameters: {...?queryParameters}
              ..removeWhere((k, v) => v == null),
            data: body,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    try {
      final fetchResult = await _dio.fetch<Map<String, dynamic>>(options);
      return _decodeResponse(
        fetchResult.data!,
        sentId: sentId,
        version: version,
        fromResultJson: fromResultJson,
      );
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, options);
      rethrow;
    }
  }

  JsonRpcResponse<RESULT> _decodeResponse<RESULT extends JsonRpcResult>(
    Map<String, dynamic> data, {
    required Object sentId,
    required String version,
    required RESULT Function(Map<String, dynamic> json) fromResultJson,
  }) {
    // A server may answer the singular JSON-RPC 2.0 `error` object or a
    // plural `errors` list (the brick envelope); both decode into one
    // [JsonRpcErrorResponse].
    final error = errorOf(data);
    final echoedId = data['id'];
    final idMatches = echoedId == null
        ? error != null
        : '$echoedId' == '$sentId';
    if (!idMatches) {
      throw StateError(
        'JSON-RPC response id $echoedId does not match request id $sentId',
      );
    }
    final responseVersion = data['jsonrpc'] is String
        ? data['jsonrpc'] as String
        : version;
    if (error != null) {
      throw JsonRpcErrorResponse(
        jsonrpc: responseVersion,
        id: echoedId ?? sentId,
        errors: decodeErrors(error),
      );
    }

    final result = data['result'];
    if (result == null) {
      throw StateError(
        'JSON-RPC response has no "result" — '
        'use notify() for fire-and-forget calls',
      );
    }
    return JsonRpcResponse(
      jsonrpc: responseVersion,
      id: echoedId,
      result: switch (result) {
        final Map<String, dynamic> map => fromResultJson(map),
        _ => throw StateError('Invalid result type'),
      },
    );
  }

  /// Sends a fire-and-forget JSON-RPC notification synchronously.
  ///
  /// Delegates to [notify]. Returns a [FutureOr] so callers may choose to
  /// await it or discard the future.
  FutureOr<void> notifySync({
    String? path,
    String? jsonrpc,
    required String method,
    String? mockId,
    Map<String, dynamic>? params,
  }) async => await notify(
    path: path,
    jsonrpc: jsonrpc,
    method: method,
    mockId: mockId,
    params: params,
  );

  /// Sends a fire-and-forget JSON-RPC notification with no expected result.
  ///
  /// [method] is the remote procedure name. [params] are optional named
  /// parameters. The server response body is ignored, whatever its type.
  Future<void> notify({
    String? path,
    String? jsonrpc,
    required String method,
    String? mockId,
    Map<String, dynamic>? params,
  }) async {
    final data = encode(
      JsonRpcRequest(
        jsonrpc: jsonrpc ?? this.jsonrpc,
        method: method,
        params: params,
      ),
    );
    if (mockId != null) data['mock'] = mockId;
    final options = Options(method: 'POST', responseType: ResponseType.plain)
        .compose(_dio.options, path ?? '', data: data)
        .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl));
    try {
      await _dio.fetch<dynamic>(options);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, options);
      rethrow;
    }
  }

  /// Sends multiple JSON-RPC calls in a single HTTP request.
  ///
  /// [path] is the batch endpoint path. An item without its own `jsonrpc`
  /// sends the service's. [bodyList] contains each individual
  /// call body including its `fromResultJson` deserializer. Returns a
  /// [List<BatchJsonRpcItem>] with a success or failure item per request,
  /// in the order sent.
  ///
  /// Throws [ArgumentError] before sending when an item has no method, no
  /// id, an id that is not an int or a String, or two items share an id. An
  /// item the server answers badly or not
  /// at all fails alone; an answer that matches no item reaches
  /// [errorLogger].
  Future<List<BatchJsonRpcItem<dynamic>>> batch(
    String path, {
    required List<BatchJsonRpcBody<dynamic>> bodyList,
  }) async {
    final data = _encodeBatch(bodyList);
    final options = _setStreamType<List<BatchJsonRpcItem<dynamic>>>(
      Options(method: 'POST')
          .compose(_dio.options, path, data: data)
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    try {
      final result = await _dio.fetch<Object?>(options);
      return decodeBatch(
        bodyList,
        result.data,
        (e, s) => errorLogger?.logError(e, s, options),
        jsonrpc: jsonrpc,
      );
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, options);
      rethrow;
    }
  }

  List<Map<String, Object?>> _encodeBatch(
    List<BatchJsonRpcBody<dynamic>> bodyList,
  ) {
    final seenIds = <String>{};
    final wire = <Map<String, Object?>>[];
    for (final body in bodyList) {
      final id = body.id;
      final method = body.method;
      if (id == null || method == null) {
        throw ArgumentError.value(
          method ?? id,
          'bodyList',
          'every batch item needs a method and an id; '
              'send a notification through notify()',
        );
      }
      requireValidId(id);
      if (!seenIds.add('$id')) {
        throw ArgumentError.value(id, 'bodyList', 'batch ids must be unique');
      }
      wire.add(
        encode(
          JsonRpcRequest(
            jsonrpc: body.jsonrpc ?? jsonrpc,
            method: method,
            params: body.params,
            id: id,
          ),
        ),
      );
    }
    return wire;
  }

  int _randomRequestId() => _random.nextInt(99999999) + 1;

  RequestOptions _setStreamType<T>(RequestOptions requestOptions) {
    if (T != dynamic &&
        !(requestOptions.responseType == ResponseType.bytes ||
            requestOptions.responseType == ResponseType.stream)) {
      if (T == String) {
        requestOptions.responseType = ResponseType.plain;
      } else {
        requestOptions.responseType = ResponseType.json;
      }
    }
    return requestOptions;
  }

  String _combineBaseUrls(String dioBaseUrl, String? baseUrl) {
    if (baseUrl == null || baseUrl.trim().isEmpty) {
      return dioBaseUrl;
    }

    final url = Uri.parse(baseUrl);

    if (url.isAbsolute) {
      return url.toString();
    }

    return Uri.parse(dioBaseUrl).resolveUri(url).toString();
  }
}
