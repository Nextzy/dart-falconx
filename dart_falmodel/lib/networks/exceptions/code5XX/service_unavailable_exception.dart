import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 503 Service Unavailable responses.
///
/// Raised when the server is temporarily unable to handle the request,
/// often due to maintenance or overload.
class ServiceUnavailableException extends NetworkServerException {
  /// Creates a [ServiceUnavailableException].
  const new({
    super.statusCode = 503,
    super.type = NetworkErrorType.serviceUnavailable,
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
  ServiceUnavailableException copyWith({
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
  }) => ServiceUnavailableException(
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
