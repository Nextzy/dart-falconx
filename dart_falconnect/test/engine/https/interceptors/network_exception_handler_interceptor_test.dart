import 'package:dart_falconnect/dart_falconnect.dart';
import 'package:dart_falmodel/dart_falmodel.dart';
import 'package:test/test.dart';

import '_scripted_adapter.dart';

void main() {
  group('a timeout', () {
    for (final (type, expected) in [
      (DioExceptionType.connectionTimeout, const Duration(seconds: 20)),
      (DioExceptionType.receiveTimeout, const Duration(seconds: 5)),
    ]) {
      test('${type.name} reports its own duration', () async {
        final dio = Dio(
          BaseOptions(
            baseUrl: 'https://a.test',
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 5),
          ),
        )..httpClientAdapter = ScriptedAdapter([failWith(type)]);
        dio.interceptors.add(DefaultNetworkExceptionHandlerInterceptor());

        await expectLater(
          dio.get<dynamic>('/x'),
          throwsA(
            isA<DioException>().having(
              (e) => (e.error! as NetworkTimeoutException).timeout,
              'timeout',
              expected,
            ),
          ),
        );
      });
    }
  });

  test('an over-cap 500 keeps its ResponseTooLargeException', () async {
    const cause = ResponseTooLargeException(limit: 10);
    final dio = Dio(BaseOptions(baseUrl: 'https://a.test'))
      ..httpClientAdapter = ScriptedAdapter([
        failLocal(
          DioException(
            requestOptions: RequestOptions(path: '/x'),
            type: DioExceptionType.badResponse,
            response: Response<void>(
              requestOptions: RequestOptions(path: '/x'),
              statusCode: 500,
            ),
            error: cause,
          ),
        ),
      ]);
    dio.interceptors.add(DefaultNetworkExceptionHandlerInterceptor());

    await expectLater(
      dio.get<dynamic>('/x'),
      throwsA(isA<DioException>().having((e) => e.error, 'error', cause)),
    );
  });
}
