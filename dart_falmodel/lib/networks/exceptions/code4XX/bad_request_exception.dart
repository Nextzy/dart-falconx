import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 400 Bad Request responses.
///
/// Raised when the server cannot process the request due to malformed syntax.
class NetworkBadRequestException extends NetworkClientException {
  /// Creates a [NetworkBadRequestException].
  const new({
    super.statusCode = 400,
    super.type = NetworkErrorType.badRequest,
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
  NetworkBadRequestException copyWith({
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
  }) => NetworkBadRequestException(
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
