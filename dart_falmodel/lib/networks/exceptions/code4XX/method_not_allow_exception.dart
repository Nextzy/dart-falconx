import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 405 Method Not Allowed responses.
///
/// Raised when the HTTP method used is not supported for the target resource.
class MethodNotAllowedException extends NetworkClientException {
  /// Creates a [MethodNotAllowedException].
  const new({
    super.statusCode = 405,
    super.type = NetworkErrorType.methodNotAllowed,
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
  MethodNotAllowedException copyWith({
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
  }) => MethodNotAllowedException(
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
