import 'package:dart_falmodel/dart_falmodel.dart';
import 'package:test/test.dart';

void main() {
  group('copyWith data', () {
    final options = SocketOptions(uri: 'wss://example.test', data: 'hello');

    test('keeps data when omitted', () {
      expect(options.copyWith(retryLimit: 1).data, 'hello');
    });

    test('replaces data with a string', () {
      expect(options.copyWith(data: 'bye').data, 'bye');
    });

    test('clears data with clearData', () {
      expect(options.copyWith(clearData: true).data, isNull);
    });
  });

  group('connectTimeout', () {
    test('defaults to 30 seconds', () {
      expect(SocketOptions().connectTimeout, const Duration(seconds: 30));
    });

    test('copyWith replaces it and equality sees it', () {
      final options = SocketOptions().copyWith(
        connectTimeout: const Duration(seconds: 5),
      );

      expect(options.connectTimeout, const Duration(seconds: 5));
      expect(options, isNot(SocketOptions()));
    });
  });
}
