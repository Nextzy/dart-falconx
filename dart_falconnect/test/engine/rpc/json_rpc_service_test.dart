// Starts a dart:io HttpServer on loopback, so it runs on the VM only.
@TestOn('vm')
library;

import 'dart:io';

import 'package:dart_falconnect/src/src.dart';
import 'package:test/test.dart';

/// Minimal result model for the loopback round trips below.
class _EchoResult extends JsonRpcModelResult {
  new(this.value);

  factory fromJson(Map<String, dynamic> json) =>
      _EchoResult(json['value'] as String);

  final String value;

  @override
  Map<String, dynamic> toJson() => {'value': value};
}

class _RecordingLogger implements ParseErrorLogger {
  final errors = <Object>[];

  @override
  void logError(
    Object error,
    StackTrace stackTrace,
    RequestOptions options, {
    Response<dynamic>? response,
  }) => errors.add(error);
}

const _nonObjectData = <Object>[
  '0x08c379a0',
  3,
  true,
  <Object>[1, 'a'],
];

void main() {
  late HttpServer server;
  late Object nextBody;
  late ContentType nextContentType;
  late int nextStatus;
  late List<String> receivedBodies;
  late List<Uri> receivedUris;
  late _RecordingLogger logger;
  late DefaultJsonRpcService service;

  setUp(() async {
    nextContentType = ContentType.json;
    nextStatus = HttpStatus.ok;
    receivedBodies = [];
    receivedUris = [];
    logger = _RecordingLogger();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen((request) async {
        receivedUris.add(request.uri);
        receivedBodies.add(await utf8.decoder.bind(request).join());
        request.response
          ..statusCode = nextStatus
          ..headers.contentType = nextContentType
          ..write(nextBody is String ? nextBody : jsonEncode(nextBody));
        await request.response.close();
      });
    service = DefaultJsonRpcService(
      Dio(),
      baseUrl: 'http://${server.address.address}:${server.port}',
      jsonrpc: '2.0',
      errorLogger: logger,
    );
  });

  tearDown(() => server.close(force: true));

  Future<JsonRpcResponse<_EchoResult>> call({
    Object? id = 1,
    Map<String, dynamic>? queryParameters,
  }) => service.request(
    path: '/rpc',
    method: 'echo',
    id: id,
    params: const {'value': 'x'},
    fromResultJson: _EchoResult.fromJson,
    queryParameters: queryParameters,
  );

  Map<String, Object?> okAnswer(Object? id, {String jsonrpc = '2.0'}) => {
    'jsonrpc': jsonrpc,
    'id': id,
    'result': {'value': 'ok'},
  };

  group('JsonRpcService.request error decoding', () {
    test('a result answer decodes through fromResultJson', () async {
      nextBody = okAnswer(1);
      final response = await call();
      expect(response.result.value, 'ok');
    });

    test('a singular `error` object becomes a JsonRpcErrorResponse', () async {
      nextBody = {
        'jsonrpc': '2.0',
        'id': 1,
        'error': {
          'category': 'INVALID_REQUEST_ERROR',
          'code': 'BAD_REQUEST',
          'userMessage': 'bad',
        },
      };
      await expectLater(
        call(),
        throwsA(
          isA<JsonRpcErrorResponse>().having(
            (e) => e.errors.map((x) => x.code).toList(),
            'codes',
            ['BAD_REQUEST'],
          ),
        ),
      );
    });

    test(
      'a plural `errors` list becomes the same JsonRpcErrorResponse',
      () async {
        nextBody = {
          'jsonrpc': '2.0',
          'id': 1,
          'errors': [
            {
              'category': 'API_ERROR',
              'code': 'INVALID_STATE',
              'userMessage': 'settled',
              'developerMessage': 'generation already CANCELLED',
            },
            {'category': 'API_ERROR', 'code': 'RATE_LIMITED'},
          ],
        };
        await expectLater(
          call(),
          throwsA(
            isA<JsonRpcErrorResponse>()
                .having((e) => e.errors.map((x) => x.code).toList(), 'codes', [
                  'INVALID_STATE',
                  'RATE_LIMITED',
                ])
                .having(
                  (e) => e.errors.first.developerMessage,
                  'developerMessage',
                  'generation already CANCELLED',
                ),
          ),
        );
      },
    );

    test('a body with neither result nor error is a StateError', () async {
      nextBody = {'jsonrpc': '2.0', 'id': 1};
      await expectLater(call(), throwsA(isA<StateError>()));
    });

    for (final data in _nonObjectData) {
      test('an error with data $data keeps the data', () async {
        nextBody = {
          'jsonrpc': '2.0',
          'id': 1,
          'error': {'code': 3, 'message': 'revert', 'data': data},
        };
        await expectLater(
          call(),
          throwsA(
            isA<JsonRpcErrorResponse>().having(
              (e) => e.errors.single.data,
              'data',
              data,
            ),
          ),
        );
      });
    }

    test('an id that is neither int nor String is an ArgumentError', () async {
      await expectLater(call(id: DateTime(2026)), throwsArgumentError);
      expect(receivedBodies, isEmpty);
    });

    test('a null-id error maps to the request that was sent', () async {
      nextBody = {
        'jsonrpc': '2.0',
        'id': null,
        'error': {'code': -32600, 'message': 'Invalid Request'},
      };
      await expectLater(
        call(id: 5),
        throwsA(
          isA<JsonRpcErrorResponse>()
              .having((e) => e.id, 'id', 5)
              .having(
                (e) => e.errors.single.category,
                'category',
                JsonRpcErrorCategory.UNKNOWN,
              )
              .having((e) => e.errors.single.code, 'code', '-32600'),
        ),
      );
    });
  });

  group('JsonRpcService.request id matching', () {
    for (final answer in <String, Map<String, Object?>>{
      'result': okAnswer(2),
      'error': {
        'jsonrpc': '2.0',
        'id': 2,
        'error': {'code': 1},
      },
      'result without id': okAnswer(null),
    }.entries) {
      test(
        'an answer with ${answer.key} for another id is a StateError',
        () async {
          nextBody = answer.value;
          await expectLater(call(), throwsA(isA<StateError>()));
        },
      );
    }

    test('a String id echoed as a String is accepted', () async {
      nextBody = okAnswer('abc');
      final response = await call(id: 'abc');
      expect(response.id, 'abc');
    });

    test('a lenient server answer decodes', () async {
      nextBody = okAnswer('7', jsonrpc: 'Nonthawit');
      final response = await call(id: 7);
      expect(response.result.value, 'ok');
    });

    test('an error with a String code decodes', () async {
      nextBody = {
        'jsonrpc': 'Nonthawit',
        'id': '7',
        'error': {'code': 'E_LIMIT', 'message': 'slow down'},
      };
      await expectLater(
        call(id: 7),
        throwsA(
          isA<JsonRpcErrorResponse>().having(
            (e) => e.errors.single.code,
            'code',
            'E_LIMIT',
          ),
        ),
      );
    });
  });

  group('JsonRpcService.request inputs and logging', () {
    test('a const queryParameters map is not mutated', () async {
      nextBody = okAnswer(1);
      await call(queryParameters: const {'v': '1', 'drop': null});
      expect(receivedUris.single.queryParameters, {'v': '1'});
    });

    test('a mutable queryParameters map keeps its null entries', () async {
      nextBody = okAnswer(1);
      final query = <String, dynamic>{'v': '1', 'drop': null};
      await call(queryParameters: query);
      expect(query, {'v': '1', 'drop': null});
    });

    test('errorLogger sees a transport error', () async {
      nextBody = 'down';
      nextStatus = HttpStatus.internalServerError;
      await expectLater(call(), throwsA(isA<DioException>()));
      expect(logger.errors.single, isA<DioException>());
    });
  });

  group('JsonRpcService.notify', () {
    for (final type in [ContentType.text, ContentType.json]) {
      test('ignores a ${type.mimeType} body that is not JSON', () async {
        nextBody = 'OK';
        nextContentType = type;
        await service.notify(path: '/rpc', method: 'ping');
        expect(jsonDecode(receivedBodies.single), {
          'jsonrpc': '2.0',
          'method': 'ping',
        });
      });
    }

    test('errorLogger sees a transport error', () async {
      nextBody = 'down';
      nextStatus = HttpStatus.internalServerError;
      await expectLater(
        service.notify(path: '/rpc', method: 'ping'),
        throwsA(isA<DioException>()),
      );
      expect(logger.errors.single, isA<DioException>());
    });
  });

  group('JsonRpcService.batch', () {
    BatchJsonRpcBody<_EchoResult> echo(Object? id) => BatchJsonRpcBody(
      id: id,
      method: 'echo',
      fromResultJson: (json) => _EchoResult.fromJson(json!),
    );

    test('sends jsonrpc and id on every item', () async {
      nextBody = [okAnswer(1)];
      await service.batch(
        '/rpc',
        bodyList: [const BatchJsonRpcBody<_EchoResult>(id: 1, method: 'a')],
      );
      expect(jsonDecode(receivedBodies.single), [
        {'jsonrpc': '2.0', 'id': 1, 'method': 'a'},
      ]);
    });

    test('an item without jsonrpc sends the service value', () async {
      nextBody = [okAnswer(1), okAnswer(2)];
      final custom = DefaultJsonRpcService(
        Dio(),
        baseUrl: 'http://${server.address.address}:${server.port}',
        jsonrpc: 'Nonthawit',
      );
      await custom.batch(
        '/rpc',
        bodyList: [
          const BatchJsonRpcBody<_EchoResult>(id: 1, method: 'a'),
          const BatchJsonRpcBody<_EchoResult>(
            jsonrpc: '2.0',
            id: 2,
            method: 'b',
          ),
        ],
      );
      expect(
        (jsonDecode(receivedBodies.single) as List<dynamic>).map(
          (item) => (item as Map<String, dynamic>)['jsonrpc'],
        ),
        ['Nonthawit', '2.0'],
      );
    });

    for (final ids in <List<Object?>>[
      [1, 1],
      [1, '1'],
      [1, null],
      [1, 1.5],
      [1, DateTime(2026)],
    ]) {
      test(
        'rejects the ids ${ids.map((i) => i.runtimeType)} and sends nothing',
        () async {
          await expectLater(
            service.batch('/rpc', bodyList: ids.map(echo).toList()),
            throwsArgumentError,
          );
          expect(receivedBodies, isEmpty);
        },
      );
    }

    test('rejects an item with no method and sends nothing', () async {
      await expectLater(
        service.batch(
          '/rpc',
          bodyList: [const BatchJsonRpcBody<_EchoResult>(id: 1, method: null)],
        ),
        throwsArgumentError,
      );
      expect(receivedBodies, isEmpty);
    });

    test('keeps an error whose data is not an object', () async {
      nextBody = [
        for (final (i, data) in _nonObjectData.indexed)
          {
            'jsonrpc': '2.0',
            'id': i,
            'error': {'code': 3, 'message': 'revert', 'data': data},
          },
      ];
      final items = await service.batch(
        '/rpc',
        bodyList: [for (var i = 0; i < _nonObjectData.length; i++) echo(i)],
      );
      expect(
        items.map((i) => (i as BatchJsonRpcFailure).error.errors.single.data),
        _nonObjectData,
      );
    });

    test('a whole-batch error object fails every item', () async {
      nextBody = {
        'jsonrpc': '2.0',
        'id': null,
        'error': {'code': -32600, 'message': 'Invalid Request'},
      };
      final items = await service.batch('/rpc', bodyList: [echo(1), echo(2)]);
      expect(items.every((i) => i.isFailure), isTrue);
    });

    test('an extra id is dropped and reaches errorLogger', () async {
      nextBody = [okAnswer(1), okAnswer(9)];
      final items = await service.batch('/rpc', bodyList: [echo(1)]);
      expect(items, hasLength(1));
      expect(logger.errors, hasLength(1));
    });

    test(
      'items answered with `error` or `errors` both become failures',
      () async {
        nextBody = [
          {
            'jsonrpc': '2.0',
            'id': 1,
            'result': {'value': 'one'},
          },
          {
            'jsonrpc': '2.0',
            'id': 2,
            'error': {'category': 'API_ERROR', 'code': 'SINGULAR'},
          },
          {
            'jsonrpc': '2.0',
            'id': 3,
            'errors': [
              {'category': 'API_ERROR', 'code': 'PLURAL_A'},
              {'category': 'API_ERROR', 'code': 'PLURAL_B'},
            ],
          },
        ];
        final items = await service.batch(
          '/rpc',
          bodyList: [
            for (final id in [1, 2, 3]) echo(id),
          ],
        );
        expect(items, hasLength(3));
        expect(
          (items[0] as BatchJsonRpcSuccess).response.result,
          isA<_EchoResult>().having((r) => r.value, 'value', 'one'),
        );
        expect(
          (items[1] as BatchJsonRpcFailure).error.errors.single.code,
          'SINGULAR',
        );
        expect(
          (items[2] as BatchJsonRpcFailure).error.errors.map((e) => e.code),
          ['PLURAL_A', 'PLURAL_B'],
        );
      },
    );

    test('errorLogger sees a transport error', () async {
      nextBody = 'down';
      nextStatus = HttpStatus.internalServerError;
      await expectLater(
        service.batch('/rpc', bodyList: [echo(1)]),
        throwsA(isA<DioException>()),
      );
      expect(logger.errors.single, isA<DioException>());
    });
  });
}
