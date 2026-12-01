import 'package:dart_falconnect/src/engine/rpc/json_rpc_codec.dart';
import 'package:dart_falconnect/src/src.dart';
import 'package:test/test.dart';

BatchJsonRpcBody<JsonRpcRawResult> _body(Object? id) =>
    BatchJsonRpcBody<JsonRpcRawResult>(
      id: id,
      method: 'm$id',
      fromResultJson: (json) => JsonRpcRawResult(json!),
    );

Map<String, Object?> _ok(Object? id) => {
  'jsonrpc': '2.0',
  'id': id,
  'result': {'ok': id},
};

String? _failureCode(BatchJsonRpcItem<dynamic> item) =>
    (item as BatchJsonRpcFailure<dynamic>).error.errors.single.code;

void main() {
  group('encode', () {
    test('writes jsonrpc, id, method, params in that order', () {
      final wire = encode(
        const JsonRpcRequest(
          jsonrpc: '2.0',
          method: 'm',
          id: 'a',
          params: {'k': 1},
        ),
      );
      expect(wire.keys, ['jsonrpc', 'id', 'method', 'params']);
      expect(wire, {
        'jsonrpc': '2.0',
        'id': 'a',
        'method': 'm',
        'params': {'k': 1},
      });
    });

    test('omits a null id and null params', () {
      final wire = encode(const JsonRpcRequest(jsonrpc: '2.0', method: 'm'));
      expect(wire, {'jsonrpc': '2.0', 'method': 'm'});
    });
  });

  group('decodeBatch', () {
    test('answers in the order sent, whatever the response order', () {
      final items = decodeBatch([_body(1), _body(2)], [_ok(2), _ok(1)], null);
      expect(
        items.map((i) => (i as BatchJsonRpcSuccess<dynamic>).response.id),
        [1, 2],
      );
    });

    test('one bad item fails only itself', () {
      final logged = <Object>[];
      final items = decodeBatch(
        [_body(1), _body(2)],
        [
          _ok(1),
          {'jsonrpc': '2.0', 'id': 2, 'result': null},
        ],
        (e, _) => logged.add(e),
      );
      expect(items[0], isA<BatchJsonRpcSuccess<dynamic>>());
      expect(items[1], isA<BatchJsonRpcFailure<dynamic>>());
      expect(_failureCode(items[1]), JsonRpcError.undecodableResponseCode);
      expect(logged, hasLength(1));
    });

    test('a throwing fromResultJson fails only its item', () {
      final items = decodeBatch(
        [
          BatchJsonRpcBody<JsonRpcRawResult>(
            id: 1,
            method: 'a',
            fromResultJson: (_) => throw const FormatException('bad'),
          ),
          _body(2),
        ],
        [_ok(1), _ok(2)],
        null,
      );
      expect(_failureCode(items[0]), JsonRpcError.undecodableResponseCode);
      expect(items[1], isA<BatchJsonRpcSuccess<dynamic>>());
    });

    test('a request with no answer fails with the no-response code', () {
      final items = decodeBatch([_body(1), _body(2)], [_ok(1)], null);
      expect(items[0], isA<BatchJsonRpcSuccess<dynamic>>());
      expect(_failureCode(items[1]), JsonRpcError.noResponseCode);
    });

    test('an extra or repeated id is dropped and logged', () {
      final logged = <Object>[];
      final items = decodeBatch(
        [_body(1)],
        [_ok(1), _ok(9), _ok(1)],
        (e, _) => logged.add(e),
      );
      expect(items, hasLength(1));
      expect(logged, hasLength(2));
    });

    test('a null-id error fails every unmatched request', () {
      final items = decodeBatch(
        [_body(1), _body(2)],
        [
          _ok(1),
          {
            'jsonrpc': '2.0',
            'id': null,
            'error': {'code': -32600, 'message': 'x'},
          },
        ],
        null,
      );
      expect(items[0], isA<BatchJsonRpcSuccess<dynamic>>());
      final failure = items[1] as BatchJsonRpcFailure<dynamic>;
      expect(failure.error.id, 2);
      expect(failure.error.errors.single.code, '-32600');
    });

    test('one error object answering the whole batch fails every item', () {
      final items = decodeBatch(
        [_body(1), _body(2)],
        {
          'jsonrpc': '2.0',
          'id': null,
          'error': {'code': -32700, 'message': 'parse'},
        },
        null,
      );
      expect(items.map(_failureCode), ['-32700', '-32700']);
    });

    for (final body in <Object?>[null, 'OK', 7, <Object?, Object?>{}]) {
      test('an undecodable body $body fails every item and is logged', () {
        final logged = <Object>[];
        final items = decodeBatch([_body(1)], body, (e, _) => logged.add(e));
        expect(logged.single.toString(), contains('${body.runtimeType}'));
        expect(
          _failureCode(items.single),
          JsonRpcError.undecodableResponseCode,
        );
      });
    }

    test('a logged anomaly never carries the answer values', () {
      final logged = <Object>[];
      decodeBatch(
        [_body(1)],
        [
          'secret-string',
          {
            'jsonrpc': '2.0',
            'result': {'accessToken': 'secret-token'},
          },
        ],
        (e, _) => logged.add(e),
      );
      expect(logged, hasLength(2));
      expect(logged.join(), isNot(contains('secret')));
    });

    test('an empty answer list fails every item with no-response', () {
      final items = decodeBatch([_body(1)], <Object?>[], null);
      expect(_failureCode(items.single), JsonRpcError.noResponseCode);
    });

    test('ids match as text, so a String echo answers an int id', () {
      final items = decodeBatch([_body(7)], [_ok('7')], null);
      expect(items.single, isA<BatchJsonRpcSuccess<dynamic>>());
    });
  });
}
