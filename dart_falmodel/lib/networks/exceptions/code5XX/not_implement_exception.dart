import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 501 Not Implemented responses.
///
/// Raised when the server does not support the functionality required to
/// fulfill the request.
// Note: The class name intentionally omits "ed" in "Implemented" — preserved
// for backward compatibility.
class NetworkNotImplementException extends NetworkServerException {
  /// Creates a [NetworkNotImplementException].
  const new({
    super.statusCode = 501,
    super.type = NetworkErrorType.notImplemented,
    super.userMessage,
    super.developerMessage,
    super.response,
    super.requestOptions,
    super.stackTrace,
    super.errors,
    super.data,
    super.originalException,
  });

  @override
  NetworkNotImplementException copyWith({
    Object? type,
    String? userMessage,
    String? developerMessage,
    Map<String, dynamic>? data,
    Object? originalException,
    StackTrace? stackTrace,
    int? statusCode,
    Response<dynamic>? response,
    RequestOptions? requestOptions,
    List<NetworkException>? errors,
  }) => NetworkNotImplementException(
    statusCode: statusCode ?? this.statusCode,
    type: type ?? this.type,
    userMessage: userMessage ?? this.userMessage,
    developerMessage: developerMessage ?? this.developerMessage,
    data: data ?? this.data,
    originalException: originalException ?? this.originalException,
    response: response ?? this.response,
    requestOptions: requestOptions ?? this.requestOptions,
    stackTrace: stackTrace ?? this.stackTrace,
    errors: errors ?? this.errors,
  );
}
