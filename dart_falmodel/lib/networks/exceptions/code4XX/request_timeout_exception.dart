import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 408 Request Timeout responses.
///
/// Raised when the server timed out waiting for the client's request.
class NetworkTimeoutException extends NetworkClientException {
  /// Creates a [NetworkTimeoutException].
  const new({
    super.statusCode = 408,
    super.type = NetworkErrorType.requestTimeout,
    super.userMessage,
    super.developerMessage,
    super.response,
    super.requestOptions,
    super.stackTrace,
    super.errors,
    super.data,
    super.originalException,
    this.timeout,
  });

  /// The duration after which the request was considered timed out.
  final Duration? timeout;

  @override
  NetworkTimeoutException copyWith({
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
    Duration? timeout,
  }) => NetworkTimeoutException(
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
    timeout: timeout ?? this.timeout,
  );
}
