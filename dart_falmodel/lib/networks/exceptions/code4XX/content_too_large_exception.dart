import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 413 Content Too Large responses.
///
/// Raised when the request body exceeds the limit the server is willing
/// to process.
class NetworkContentTooLargeException extends NetworkClientException {
  /// Creates a [NetworkContentTooLargeException].
  const new({
    super.statusCode = 413,
    super.type = NetworkErrorType.contentTooLarge,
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
  NetworkContentTooLargeException copyWith({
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
  }) => NetworkContentTooLargeException(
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
