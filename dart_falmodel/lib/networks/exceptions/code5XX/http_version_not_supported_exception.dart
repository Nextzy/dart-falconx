import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 505 HTTP Version Not Supported responses.
///
/// Raised when the server does not support the HTTP protocol version used
/// in the request.
class NetworkHttpVersionNotSupportedException extends NetworkServerException {
  /// Creates a [NetworkHttpVersionNotSupportedException].
  const new({
    super.statusCode = 505,
    super.type = NetworkErrorType.httpVersionNotSupported,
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
  NetworkHttpVersionNotSupportedException copyWith({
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
  }) => NetworkHttpVersionNotSupportedException(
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
