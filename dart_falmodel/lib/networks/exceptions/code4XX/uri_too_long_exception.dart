import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 414 URI Too Long responses.
///
/// Raised when the URI provided in the request is longer than the server
/// is willing to interpret.
class NetworkUriTooLongException extends NetworkClientException {
  /// Creates a [NetworkUriTooLongException].
  const new({
    super.statusCode = 414,
    super.type = NetworkErrorType.uriTooLong,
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
  NetworkUriTooLongException copyWith({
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
  }) => NetworkUriTooLongException(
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
