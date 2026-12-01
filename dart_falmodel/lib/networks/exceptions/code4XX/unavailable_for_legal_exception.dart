import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 451 Unavailable For Legal Reasons responses.
///
/// Raised when the server is denying access to the resource due to
/// legal demands.
class NetworkUnavailableForLegalException extends NetworkClientException {
  /// Creates a [NetworkUnavailableForLegalException].
  const new({
    super.statusCode = 451,
    super.type = NetworkErrorType.unavailableForLegal,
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
  NetworkUnavailableForLegalException copyWith({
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
  }) => NetworkUnavailableForLegalException(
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
