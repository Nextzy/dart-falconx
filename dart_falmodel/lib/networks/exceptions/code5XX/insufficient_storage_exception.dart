import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 507 Insufficient Storage responses.
///
/// Raised when the server is unable to store the representation needed
/// to complete the request.
class NetworkInsufficientStorageException extends NetworkServerException {
  /// Creates a [NetworkInsufficientStorageException].
  const new({
    super.statusCode = 507,
    super.type = NetworkErrorType.insufficientStorage,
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
  NetworkInsufficientStorageException copyWith({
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
  }) => NetworkInsufficientStorageException(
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
