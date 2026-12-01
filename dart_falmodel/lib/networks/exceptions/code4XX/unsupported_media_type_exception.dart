import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 415 Unsupported Media Type responses.
///
/// Raised when the request's media type is not supported by the server.
class NetworkUnsupportedMediaTypeException extends NetworkClientException {
  /// Creates a [NetworkUnsupportedMediaTypeException].
  const new({
    super.statusCode = 415,
    super.type = NetworkErrorType.unsupportedMediaType,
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
  NetworkUnsupportedMediaTypeException copyWith({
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
  }) => NetworkUnsupportedMediaTypeException(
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
