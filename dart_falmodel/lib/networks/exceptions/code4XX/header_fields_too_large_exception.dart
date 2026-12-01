import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 431 Request Header Fields Too Large responses.
///
/// Raised when the server refuses to process the request because header
/// fields are too large.
class NetworkHeaderFieldsTooLargeException extends NetworkClientException {
  /// Creates a [NetworkHeaderFieldsTooLargeException].
  const new({
    super.statusCode = 431,
    super.type = NetworkErrorType.headerFieldsTooLarge,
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
  NetworkHeaderFieldsTooLargeException copyWith({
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
  }) => NetworkHeaderFieldsTooLargeException(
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
