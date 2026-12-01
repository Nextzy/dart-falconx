import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 504 Gateway Timeout responses.
///
/// Raised when the server acting as a gateway did not receive a timely
/// response from upstream.
class NetworkGatewayTimeoutException extends NetworkServerException {
  /// Creates a [NetworkGatewayTimeoutException].
  const new({
    super.statusCode = 504,
    super.type = NetworkErrorType.gatewayTimeout,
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

  /// The timeout duration in seconds, if provided by the server.
  final int? timeout;

  @override
  NetworkGatewayTimeoutException copyWith({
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
    int? timeout,
  }) => NetworkGatewayTimeoutException(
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
