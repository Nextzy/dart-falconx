import 'dart:async';

import 'package:dart_falconnect/dart_falconnect.dart';
import 'package:dart_falmodel/dart_falmodel.dart';
import 'package:test/test.dart';

void main() {
  test('last result survives the source ending', () async {
    final uncaught = <Object>[];
    final results = <Result<int>>[];

    await runZonedGuarded(() async {
      await SocketBoundResource.asStream<int, String>(
        createCallStream: () => Stream.value('x'),
        processResponse: (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return 1;
        },
      ).forEach(results.add);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }, (error, _) => uncaught.add(error));

    expect(uncaught, isEmpty);
    expect(results.map((r) => r.valueOrNull), [1]);
  });

  test('results keep source order', () async {
    final source = StreamController<int>();
    final emitted = SocketBoundResource.asStream<int, int>(
      createCallStream: () => source.stream,
      processResponse: (value) async {
        await Future<void>.delayed(Duration(milliseconds: value == 1 ? 50 : 1));
        return value;
      },
    ).map((r) => r.valueOrNull).toList();

    source
      ..add(1)
      ..add(2);
    await source.close();

    expect(await emitted, [1, 2]);
  });

  test('an Error thrown in processResponse becomes Result.failure', () async {
    final results = await SocketBoundResource.asStream<int, String>(
      createCallStream: () => Stream.value('x'),
      processResponse: (_) => throw StateError('boom'),
    ).toList();

    expect(results, hasLength(1));
    expect(results.single.isFailure, isTrue);
    expect(results.single.exception.originalException, isA<StateError>());
  });

  test('error callback sees the failure; a throwing one replaces it', () async {
    final seen = <Object>[];
    final seenResults = await SocketBoundResource.asStream<int, String>(
      createCallStream: () => Stream.value('x'),
      processResponse: (_) => throw StateError('boom'),
      error: (e, _) => seen.add(e),
    ).toList();

    expect(seen.single, isA<StateError>());
    expect(seenResults.single.exception.originalException, isA<StateError>());

    final thrownResults = await SocketBoundResource.asStream<int, String>(
      createCallStream: () => Stream.value('x'),
      processResponse: (_) => throw StateError('boom'),
      error: (e, _) => throw ArgumentError('callback'),
    ).toList();

    expect(
      thrownResults.single.exception.originalException,
      isA<ArgumentError>(),
    );
  });

  test('saveCallResult completes before the result is emitted', () async {
    final events = <String>[];
    await SocketBoundResource.asStream<int, int>(
      createCallStream: () => Stream.value(1),
      whenSave: (_) => true,
      saveCallResult: (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        events.add('saved');
      },
    ).forEach((_) => events.add('emitted'));

    expect(events, ['saved', 'emitted']);
  });

  test(
    'a source error becomes Result.failure and the stream goes on',
    () async {
      final source = StreamController<int>();
      final emitted = SocketBoundResource.asStream<int, int>(
        createCallStream: () => source.stream,
      ).toList();

      source
        ..add(1)
        ..addError(StateError('lost'))
        ..add(2);
      await source.close();

      final results = await emitted;
      expect(results.map((r) => r.isSuccess), [true, false, true]);
    },
  );
}
