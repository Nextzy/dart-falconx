import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 416 Range Not Satisfiable responses.
///
/// Raised when the server cannot serve the requested byte range.
class NetworkRangeNotSatisfiableException extends NetworkClientException {
  /// Creates a [NetworkRangeNotSatisfiableException].
  const new({
    super.statusCode = 416,
    super.type = NetworkErrorType.rangeNotSatisfiable,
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
  NetworkRangeNotSatisfiableException copyWith({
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
  }) => NetworkRangeNotSatisfiableException(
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
