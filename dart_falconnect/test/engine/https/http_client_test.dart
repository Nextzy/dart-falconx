import 'package:dart_falconnect/dart_falconnect.dart';
import 'package:dart_falconnect/src/engine/https/interceptors/log_redaction.dart'
    show truncatedMarker;
import 'package:dart_falmodel/dart_falmodel.dart';
import 'package:test/test.dart';

import 'interceptors/_scripted_adapter.dart';

class _Client extends BaseHttpClient {
  new(HttpClientAdapter adapter)
    : super(
        dio: Dio()..httpClientAdapter = adapter,
        config: const HttpClientConfig(baseUrl: 'https://a.test'),
      );
}

class _Body extends BaseRequestBody {
  const new();

  @override
  List<Object?> get props => [];

  @override
  Map<String, Object?> toJson() => {'name': 'falcon'};
}

/// Records whether each request asked for a token.
class _TokenSpy extends Interceptor {
  final List<bool> useToken = [];

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    useToken.add(options.useToken);
    handler.next(options);
  }
}

Reply _body(String json) =>
    (_) => ResponseBody.fromString(
      json,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Map<String, dynamic> _echo(Map<String, dynamic> json) => json;

Matcher _invalidFormat() => throwsA(
  isA<DioException>().having(
    (e) => e.error,
    'error',
    isA<CommonException>().having(
      (c) => c.type,
      'type',
      InputErrorType.invalidFormat,
    ),
  ),
);

void main() {
  group('request methods', () {
    test('each method sends its verb, path, query, and body', () async {
      final adapter = ScriptedAdapter([reply(200)]);
      final client = _Client(adapter);

      await client.get('/g', queryParameters: {'q': 1}, converter: _echo);
      await client.post('/p', data: const _Body(), converter: _echo);
      await client.postFormData(
        '/pf',
        data: FormData.fromMap({'a': 'b'}),
        converter: _echo,
      );
      await client.patch('/pa', data: const _Body(), converter: _echo);
      await client.put('/pu', data: const _Body(), converter: _echo);
      await client.putFormData(
        '/puf',
        data: FormData.fromMap({'a': 'b'}),
        converter: _echo,
      );
      await client.delete('/d', data: const _Body(), converter: _echo);

      expect(adapter.requests.map((r) => '${r.method} ${r.uri.path}'), [
        'GET /g',
        'POST /p',
        'POST /pf',
        'PATCH /pa',
        'PUT /pu',
        'PUT /puf',
        'DELETE /d',
      ]);
      expect(adapter.requests[0].uri.queryParameters, {'q': '1'});
      expect(adapter.requests[1].data, {'name': 'falcon'});
      expect(adapter.requests[2].data, isA<FormData>());
      expect(adapter.requests[6].data, {'name': 'falcon'});
    });

    test('every method accepts an async converter', () async {
      final client = _Client(ScriptedAdapter([reply(200)]));

      final response = await client.post<int>(
        '/p',
        converter: (json) async => json['status']! as int,
      );

      expect(response.data, 200);
    });

    test('a null query value is accepted', () async {
      final adapter = ScriptedAdapter([reply(200)]);
      final client = _Client(adapter);

      await client.get(
        '/g',
        queryParameters: {'a': 1, 'b': null},
        converter: _echo,
      );

      expect(adapter.requests.single.uri.path, '/g');
    });

    test('isUseToken reaches interceptors as useToken', () async {
      final spy = _TokenSpy();
      final client = _Client(ScriptedAdapter([reply(200)]))
        ..addInterceptors([spy]);

      await client.get('/a', converter: _echo);
      await client.get('/b', isUseToken: false, converter: _echo);
      await client.dio.get<dynamic>('/raw');

      expect(spy.useToken, [true, false, true]);
    });

    test('isUseToken falls back to Options.useToken, then to true', () async {
      final spy = _TokenSpy();
      final client = _Client(ScriptedAdapter([reply(200)]))
        ..addInterceptors([spy]);

      await client.get(
        '/a',
        options: Options()..useToken = false,
        converter: _echo,
      );
      await client.get(
        '/b',
        options: Options()..useToken = false,
        isUseToken: true,
        converter: _echo,
      );
      await client.get('/c', converter: _echo);

      expect(spy.useToken, [false, true, true]);
    });

    test('configure throws for auth with a hostless baseUrl and no '
        'allowedHosts, and keeps the configuration', () {
      final client = _Client(ScriptedAdapter([reply(200)]));
      AuthConfig auth({Set<String>? allowedHosts}) => AuthConfig(
        accessToken: () => 't',
        refresh: () async => true,
        allowedHosts: allowedHosts,
      );

      for (final baseUrl in ['', '/api', 'api.example.com']) {
        expect(
          () => client.configure(
            HttpClientConfig(baseUrl: baseUrl, auth: auth()),
          ),
          throwsArgumentError,
          reason: 'baseUrl: "$baseUrl"',
        );
      }
      expect(client.baseUrl, 'https://a.test');
      for (final hosts in [
        {'https://a.test'},
        <String>{},
      ]) {
        expect(
          () => client.configure(
            HttpClientConfig(auth: auth(allowedHosts: hosts)),
          ),
          throwsArgumentError,
          reason: 'allowedHosts: $hosts',
        );
      }
      expect(
        () => client.configure(
          HttpClientConfig(auth: auth(allowedHosts: {'a.test'})),
        ),
        returnsNormally,
      );
    });

    test('the caller options are not changed', () async {
      final client = _Client(ScriptedAdapter([reply(200)]));
      final options = Options(headers: {'X-A': '1'});

      await client.get(
        '/a',
        options: options,
        isUseToken: false,
        converter: _echo,
      );

      expect(options.method, isNull);
      expect(options.extra, isNull);
    });
  });

  group('mapJson', () {
    test('a JSON array body fails with invalidFormat', () {
      final client = _Client(ScriptedAdapter([_body('[1, 2]')]));

      expect(client.get('/a', converter: _echo), _invalidFormat());
    });

    test('an empty JSON body fails with invalidFormat', () {
      final client = _Client(ScriptedAdapter([_body('')]));

      expect(client.get('/a', converter: _echo), _invalidFormat());
    });

    test('a throwing converter fails with invalidFormat and keeps the '
        'original exception', () async {
      final client = _Client(ScriptedAdapter([reply(200)]));

      await expectLater(
        client.get<int>(
          '/a',
          converter: (json) => throw const FormatException('bad'),
        ),
        throwsA(
          isA<DioException>().having(
            (e) => (e.error! as CommonException).originalException,
            'originalException',
            isA<FormatException>(),
          ),
        ),
      );
    });

    test('catchError sees a parse failure', () async {
      final client = _Client(ScriptedAdapter([_body('[1]')]));

      final response = await client.get<String>(
        '/a',
        converter: (json) => 'parsed',
        catchError: (e, st) => 'fallback',
      );

      expect(response.data, 'fallback');
    });

    test('a String body still arrives under result', () async {
      final client = _Client(
        ScriptedAdapter([(_) => ResponseBody.fromString('plain', 200)]),
      );

      final response = await client.get('/a', converter: _echo);

      expect(response.data, {'result': 'plain'});
    });
  });

  group('dispose', () {
    Matcher disposedClient() => throwsA(
      isA<DioException>().having((e) => e.error, 'error', isA<StateError>()),
    );

    test('a request after dispose is rejected, and the original adapter '
        'is never called', () async {
      final original = ScriptedAdapter([reply(200)]);
      final client = _Client(original)
        ..configure(
          const HttpClientConfig(
            baseUrl: 'https://a.test',
            ioAdapter: IoAdapterConfig(),
          ),
        )
        ..dispose();

      await expectLater(client.get('/a', converter: _echo), disposedClient());

      expect(original.requests, isEmpty);
    });

    test('a client with no adapter box is rejected too', () async {
      final original = ScriptedAdapter([reply(200)]);
      final client = _Client(original)..dispose();

      await expectLater(client.get('/a', converter: _echo), disposedClient());

      expect(original.requests, isEmpty);
    });

    test('configure without an adapter box after dispose restores the '
        'original adapter', () async {
      final original = ScriptedAdapter([reply(200)]);
      final client = _Client(original)
        ..configure(
          const HttpClientConfig(
            baseUrl: 'https://a.test',
            ioAdapter: IoAdapterConfig(),
          ),
        )
        ..dispose()
        ..configure(const HttpClientConfig(baseUrl: 'https://a.test'));

      await client.get('/a', converter: _echo);

      expect(original.requests, hasLength(1));
    });

    test('configure with an adapter box after dispose builds a new '
        'adapter', () async {
      final original = ScriptedAdapter([reply(200)]);
      const config = HttpClientConfig(
        baseUrl: 'http://127.0.0.1:1',
        ioAdapter: IoAdapterConfig(),
      );
      final client = _Client(original)
        ..configure(config)
        ..dispose()
        ..configure(config);

      final outcome = await client
          .get('/a', converter: _echo)
          .then<Object?>((response) => response, onError: (Object e) => e);

      expect(
        outcome,
        isNot(
          isA<DioException>().having(
            (e) => e.error,
            'error',
            isA<StateError>(),
          ),
        ),
      );
    });
  });

  group('log', () {
    test('a throwing logPrint never fails a 200', () async {
      final client = _Client(ScriptedAdapter([reply(200)]))
        ..configure(
          HttpClientConfig(
            baseUrl: 'https://a.test',
            log: LogConfig(logPrint: (line) => throw StateError('sink closed')),
          ),
        );

      final response = await client.get('/a', converter: _echo);

      expect(response.statusCode, 200);
    });

    test('the pretty log cuts a body at maxBodyBytes', () async {
      final lines = <String>[];
      final client =
          _Client(ScriptedAdapter([_body('{"text":"${'z' * 5000}"}')]))
            ..configure(
              HttpClientConfig(
                baseUrl: 'https://a.test',
                log: LogConfig(
                  maxBodyBytes: 64,
                  diagnostics: false,
                  logPrint: (line) => lines.add('$line'),
                ),
              ),
            );

      await client.get('/a', converter: _echo);

      final printed = lines.join('\n');
      expect(printed, contains('z' * 20));
      expect(printed, isNot(contains('z' * 65)));
      expect(lines, contains(truncatedMarker));
    });
  });
}
