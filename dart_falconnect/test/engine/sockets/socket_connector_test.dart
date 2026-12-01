@TestOn('vm')
library;

import 'dart:async';

import 'package:dart_falconnect/src/engine/sockets/socket_connector_io.dart';
import 'package:test/test.dart';

void main() {
  test('a synchronous connect failure leaves no timer behind', () async {
    final uncaught = <Object>[];
    await runZonedGuarded(() async {
      expect(
        () => connectSocket(
          Uri.parse('ws:///ws'),
          connectTimeout: const Duration(milliseconds: 100),
        ),
        throwsArgumentError,
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }, (error, stackTrace) => uncaught.add(error));

    expect(uncaught, isEmpty);
  });
}
