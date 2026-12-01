import 'package:dart_falmodel/src/src.dart';
import 'package:test/test.dart';

void main() {
  group('JsonRpcError.data', () {
    test('defaults to null when omitted', () {
      const err = JsonRpcError(
        category: JsonRpcErrorCategory.API_ERROR,
        code: 'TEST',
      );
      expect(err.data, isNull);
    });

    test('stores structured payload', () {
      const err = JsonRpcError(
        category: JsonRpcErrorCategory.API_ERROR,
        code: 'TEST',
        data: {
          'providers': ['GOOGLE', 'APPLE'],
        },
      );
      expect((err.data! as Map<String, dynamic>)['providers'], [
        'GOOGLE',
        'APPLE',
      ]);
    });

    test('toJson omits data when null (includeIfNull=false)', () {
      const err = JsonRpcError(
        category: JsonRpcErrorCategory.API_ERROR,
        code: 'TEST',
      );
      expect(err.toJson().containsKey('data'), isFalse);
    });

    test('toJson includes data when non-null', () {
      const err = JsonRpcError(
        category: JsonRpcErrorCategory.API_ERROR,
        code: 'TEST',
        data: {'foo': 'bar'},
      );
      expect(err.toJson()['data'], {'foo': 'bar'});
    });

    test('fromJson round-trips data', () {
      final json = {
        'category': 'API_ERROR',
        'code': 'TEST',
        'userMessage': 'oops',
        'data': {
          'providers': ['GOOGLE'],
        },
      };
      final err = JsonRpcError.fromJson(json);
      expect(err.data, {
        'providers': ['GOOGLE'],
      });
    });

    test('invalidRequest factory forwards data', () {
      final err = JsonRpcError.invalidRequest(code: 'X', data: const {'k': 1});
      expect(err.data, {'k': 1});
    });
  });

  group('JsonRpcError.fromJson leniency', () {
    test('a spec error object decodes with an UNKNOWN category', () {
      final err = JsonRpcError.fromJson(const {
        'code': -32601,
        'message': 'Method not found',
      });
      expect(err.category, JsonRpcErrorCategory.UNKNOWN);
      expect(err.code, '-32601');
      expect(err.developerMessage, 'Method not found');
    });

    test('a String code and an unknown category decode', () {
      final err = JsonRpcError.fromJson(const {
        'category': 'AUTH_ERROR',
        'code': 'E1',
      });
      expect(err.category, JsonRpcErrorCategory.UNKNOWN);
      expect(err.code, 'E1');
    });

    test('a developerMessage wins over the spec message', () {
      final err = JsonRpcError.fromJson(const {
        'code': 1,
        'message': 'spec',
        'developerMessage': 'ours',
      });
      expect(err.developerMessage, 'ours');
    });
  });

  group('JsonRpcError.data', () {
    for (final data in <Object>[
      '0x08c379a0',
      3,
      2.5,
      true,
      <Object>[1, 'a'],
    ]) {
      test('keeps the non-object value $data', () {
        final err = JsonRpcError.fromJson({'code': 3, 'data': data});
        expect(err.data, data);
        expect(err.toJson()['data'], data);
      });
    }
  });

  group('JsonRpcError.data is immutable', () {
    final json = <String, dynamic>{
      'code': 3,
      'data': {
        'trace': 'x',
        'list': [1],
      },
    };

    test('a decoded map and its nested values cannot be changed', () {
      final data = JsonRpcError.fromJson(json).data! as Map<String, dynamic>;
      expect(() => data.remove('trace'), throwsUnsupportedError);
      expect(
        () => (data['list'] as List<dynamic>).add(2),
        throwsUnsupportedError,
      );
    });

    test('two decoded errors do not share one map', () {
      final a = JsonRpcError.fromJson(json);
      final b = JsonRpcError.fromJson(json);
      expect(identical(a.data, b.data), isFalse);
      expect(a, b);
    });

    test('a decoded list cannot be changed', () {
      final data = JsonRpcError.fromJson({
        'code': 3,
        'data': [1],
      }).data!;
      expect(() => (data as List<dynamic>).add(2), throwsUnsupportedError);
    });
  });

  group('JSON-RPC ids', () {
    final decoders = <String, void Function(Object id)>{
      'JsonRpcRequest': (id) =>
          JsonRpcRequest.fromJson({'jsonrpc': '2.0', 'method': 'm', 'id': id}),
      'JsonRpcResponse': (id) => JsonRpcResponse<JsonRpcRawResult>.fromJson({
        'jsonrpc': '2.0',
        'id': id,
        'result': <String, dynamic>{},
      }, (_) => const JsonRpcRawResult({})),
      'JsonRpcErrorResponse': (id) => JsonRpcErrorResponse.fromJson({
        'jsonrpc': '2.0',
        'id': id,
        'errors': <Object>[],
      }),
    };
    for (final decoder in decoders.entries) {
      for (final id in <Object>[
        true,
        1.5,
        <Object>[1],
        <String, Object>{},
      ]) {
        test('${decoder.key}.fromJson rejects the id $id', () {
          expect(
            () => decoder.value(id),
            throwsA(
              isA<CheckedFromJsonException>().having(
                (e) => e.innerError,
                'innerError',
                isA<ArgumentError>(),
              ),
            ),
          );
        });
      }
    }

    for (final id in <Object?>[1, 'a-1', null]) {
      test('JsonRpcRequest round-trips id $id', () {
        final request = JsonRpcRequest.fromJson({
          'jsonrpc': '2.0',
          'method': 'm',
          'id': id,
        });
        expect(request.id, id);
        expect(request.toJson()['id'], id);
      });
    }

    test('JsonRpcErrorResponse keeps a null id', () {
      final response = JsonRpcErrorResponse.single(
        jsonrpc: '2.0',
        id: null,
        error: JsonRpcError.internal(),
      );
      expect(response.id, isNull);
      expect(JsonRpcErrorResponse.fromJson(response.toJson()).id, isNull);
    });
  });
}
