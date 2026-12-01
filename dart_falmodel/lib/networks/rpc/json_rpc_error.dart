import 'package:dart_falmodel/src/src.dart';

part 'generated/json_rpc_error.freezed.dart';

part 'generated/json_rpc_error.g.dart';

/// Domain-level exception that maps directly to a JSON-RPC error object.
///
/// Throw this anywhere in the service layer; the API boundary catches it and
/// serialises it into [JsonRpcErrorResponse]. `data` is any JSON value, as
/// the spec allows; a service error carries a map.
@freezed
sealed class JsonRpcError with _$JsonRpcError implements Exception {
  const factory({
    @JsonKey(
      defaultValue: JsonRpcErrorCategory.UNKNOWN,
      unknownEnumValue: JsonRpcErrorCategory.UNKNOWN,
    )
    required JsonRpcErrorCategory category,
    required String code,
    String? userMessage,
    @JsonKey(includeIfNull: false) String? developerMessage,
    @JsonKey(includeIfNull: false) Object? data,
  }) = _JsonRpcError;

  const new _();

  /// Decodes a service error object or a JSON-RPC 2.0 spec error object.
  ///
  /// An int `code` is stored as its String form, a missing or unknown
  /// `category` becomes [JsonRpcErrorCategory.UNKNOWN], and the spec
  /// `message` fills `developerMessage` when that is absent. A map or list
  /// `data` is stored as an unmodifiable deep copy.
  factory fromJson(Map<String, dynamic> json) => _$JsonRpcErrorFromJson({
    ...json,
    if (json['code'] case final int code) 'code': '$code',
    if (json['message'] case final String message
        when json['developerMessage'] == null)
      'developerMessage': message,
    if (json.containsKey('data')) 'data': _unmodifiable(json['data']),
  });

  /// Convenience factory for [JsonRpcErrorCategory.INVALID_REQUEST_ERROR].
  factory invalidRequest({
    required String code,
    String? userMessage,
    String? developerMessage,
    Map<String, dynamic>? data,
  }) => JsonRpcError(
    category: JsonRpcErrorCategory.INVALID_REQUEST_ERROR,
    code: code,
    userMessage: userMessage,
    developerMessage: developerMessage,
    data: data,
  );

  factory external({
    required String code,
    String? userMessage,
    String? developerMessage,
    Map<String, dynamic>? data,
  }) => JsonRpcError(
    category: JsonRpcErrorCategory.EXTERNAL_API_ERROR,
    code: code,
    userMessage: userMessage,
    developerMessage: developerMessage,
    data: data,
  );

  /// Convenience factory for method-not-found errors.
  factory methodNotImplement({
    String? userMessage,
    String? developerMessage,
    Map<String, dynamic>? data,
  }) => JsonRpcError(
    category: JsonRpcErrorCategory.INVALID_REQUEST_ERROR,
    code: JsonRpcApiErrorTypeEnum.METHOD_NOT_IMPLEMENTED.name,
    userMessage: userMessage,
    developerMessage: developerMessage,
    data: data,
  );

  /// Convenience factory for invalid-params errors.
  factory invalidParams({
    required String code,
    String? userMessage,
    String? developerMessage,
    Map<String, dynamic>? data,
  }) => JsonRpcError(
    category: JsonRpcErrorCategory.INVALID_REQUEST_ERROR,
    code: code,
    userMessage: userMessage,
    developerMessage: developerMessage,
    data: data,
  );

  /// Convenience factory for [JsonRpcErrorCategory.API_ERROR].
  factory internal({
    String? code,
    String? userMessage,
    String? developerMessage,
    Map<String, dynamic>? data,
  }) => JsonRpcError(
    category: JsonRpcErrorCategory.API_ERROR,
    code: code ?? JsonRpcApiErrorTypeEnum.INTERNAL_SERVER_ERROR.name,
    userMessage: userMessage,
    developerMessage: developerMessage,
    data: data,
  );

  /// Code of a synthesized failure for a request the server never answered.
  static const String noResponseCode = 'NO_RESPONSE';

  /// Code of a synthesized failure for an answer that could not be decoded.
  static const String undecodableResponseCode = 'UNDECODABLE_RESPONSE';

  static Object? _unmodifiable(Object? value) => switch (value) {
    final Map<Object?, Object?> map => Map<String, dynamic>.unmodifiable({
      for (final entry in map.entries)
        '${entry.key}': _unmodifiable(entry.value),
    }),
    final List<Object?> list => List<Object?>.unmodifiable(
      list.map(_unmodifiable),
    ),
    _ => value,
  };
}
