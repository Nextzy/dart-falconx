import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 421 Misdirected Request responses.
///
/// Raised when the request was directed at a server unable to produce
/// a response.
class NetworkMisdirectedRequestException extends NetworkClientException {
  /// Creates a [NetworkMisdirectedRequestException].
  const new({
    super.statusCode = 421,
    super.type = NetworkErrorType.misdirectedRequest,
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
  NetworkMisdirectedRequestException copyWith({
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
  }) => NetworkMisdirectedRequestException(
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
