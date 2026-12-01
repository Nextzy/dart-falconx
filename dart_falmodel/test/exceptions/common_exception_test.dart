import 'package:dart_falmodel/src/src.dart';
import 'package:test/test.dart';

void main() {
  group('CommonException.data', () {
    test('defaults to null when omitted', () {
      const ex = CommonException(type: 'TEST');
      expect(ex.data, isNull);
    });

    test('stores Map<String, dynamic> payload verbatim', () {
      const payload = {
        'providers': ['GOOGLE', 'APPLE'],
        'count': 2,
      };
      const ex = CommonException(type: 'TEST', data: payload);
      expect(ex.data, payload);
    });

    test('copyWith preserves existing data when not overridden', () {
      const ex = CommonException(type: 'TEST', data: {'foo': 'bar'});
      final copy = ex.copyWith(userMessage: 'updated');
      expect(copy.data, {'foo': 'bar'});
    });

    test('copyWith replaces data when explicitly passed', () {
      const ex = CommonException(type: 'TEST', data: {'foo': 'bar'});
      final copy = ex.copyWith(data: const {'baz': 1});
      expect(copy.data, {'baz': 1});
    });

    test('toString appends Data line when non-null', () {
      const ex = CommonException(type: 'TEST', data: {'k': 'v'});
      expect(ex.toString(), contains('Data: {k: v}'));
    });

    test('toString omits Data line when null', () {
      const ex = CommonException(type: 'TEST');
      expect(ex.toString(), isNot(contains('Data:')));
    });

    test('toJsonRpcError forwards data', () {
      const ex = JsonRpcDomainLayerException(
        type: JsonRpcRequestErrorTypeEnum.BAD_REQUEST,
        data: {
          'providers': ['GOOGLE'],
        },
      );
      final err = ex.toJsonRpcError();
      expect(err.data, {
        'providers': ['GOOGLE'],
      });
    });
  });

  group('CommonException.toJsonRpcError category', () {
    test('maps a JsonRpcApiErrorTypeEnum type to API_ERROR', () {
      const ex = CommonException(
        type: JsonRpcApiErrorTypeEnum.INTERNAL_SERVER_ERROR,
      );
      expect(ex.toJsonRpcError().category, JsonRpcErrorCategory.API_ERROR);
    });

    test(
      'maps a JsonRpcExternalApiErrorTypeEnum type to EXTERNAL_API_ERROR',
      () {
        const ex = CommonException(
          type: JsonRpcExternalApiErrorTypeEnum.BAD_REQUEST,
        );
        expect(
          ex.toJsonRpcError().category,
          JsonRpcErrorCategory.EXTERNAL_API_ERROR,
        );
      },
    );

    test(
      'maps a JsonRpcRequestErrorTypeEnum type to INVALID_REQUEST_ERROR',
      () {
        const ex = CommonException(
          type: JsonRpcRequestErrorTypeEnum.BAD_REQUEST,
        );
        expect(
          ex.toJsonRpcError().category,
          JsonRpcErrorCategory.INVALID_REQUEST_ERROR,
        );
      },
    );
  });

  group('NetworkException.copyWith', () {
    test('keeps the concrete type and the HTTP fields', () {
      final options = RequestOptions(path: '/x');
      final response = Response<dynamic>(
        requestOptions: options,
        statusCode: 404,
      );
      const inner = NetworkBadRequestException();
      final original = NetworkNotFoundException(
        response: response,
        requestOptions: options,
        errors: const [inner],
      );

      final copy = original.copyWith(userMessage: 'gone');

      expect(copy, isA<NetworkNotFoundException>());
      final network = copy as NetworkException;
      expect(network.statusCode, 404);
      expect(network.response, same(response));
      expect(network.requestOptions, same(options));
      expect(network.errors, [inner]);
      expect(network.userMessage, 'gone');
    });

    test('keeps the timeout of a NetworkGatewayTimeoutException', () {
      const original = NetworkGatewayTimeoutException(timeout: 30);

      final copy = original.copyWith(userMessage: 'slow');

      expect(copy.timeout, 30);
    });

    test('keeps data and originalException', () {
      final cause = StateError('cause');
      final original = NetworkNotFoundException(
        data: const {'k': 'v'},
        originalException: cause,
      );

      final copy = original.copyWith(userMessage: 'gone');

      expect(copy.data, {'k': 'v'});
      expect(copy.originalException, same(cause));
    });

    test('keeps the timeout of a NetworkTimeoutException', () {
      const original = NetworkTimeoutException(timeout: Duration(seconds: 3));

      final copy = original.copyWith(userMessage: 'slow');

      expect(copy.timeout, const Duration(seconds: 3));
    });
  });
}
