import 'package:ansicolor/ansicolor.dart';
import 'package:dart_falconnect/dart_falconnect.dart';
import 'package:dart_falmodel/dart_falmodel.dart';
import 'package:test/test.dart';

const _secret = 'sekret-123';

void main() {
  late List<String> lines;
  late SocketLogInterceptor logger;

  SocketOptions options({String? data}) => SocketOptions(
    uri: 'wss://host.test/ws?token=$_secret&room=7',
    data: data,
  );

  SocketResponse response(String data) =>
      SocketResponse(data: data, requestOptions: options());

  String printed() => lines.join('\n');

  setUp(() {
    lines = [];
    logger = SocketLogInterceptor(logPrint: (line) => lines.add('$line'));
  });

  test('a request prints its URL with the token value redacted', () async {
    await logger.onRequest(options());

    expect(printed(), contains('token=REDACTED'));
    expect(printed(), contains('room=7'));
    expect(printed(), isNot(contains(_secret)));
  });

  test('a JSON frame prints with secret keys redacted at any depth', () async {
    await logger.onResponse(
      response('{"token":"$_secret","x":1,"a":[{"password":"$_secret"}]}'),
    );

    expect(printed(), isNot(contains(_secret)));
    expect(printed(), contains('"x": 1'));
    expect(printed(), contains('"token": "REDACTED"'));
    expect(printed(), contains('"password": "REDACTED"'));
  });

  test('a request body is redacted like a response frame', () async {
    await logger.onRequest(options(data: '{"token":"$_secret"}'));

    expect(printed(), isNot(contains(_secret)));
  });

  for (final frame in [_secret, '"$_secret"', '12$_secret{']) {
    test(
      'a frame that is not a JSON object or array prints its length',
      () async {
        await logger.onResponse(response(frame));

        expect(printed(), isNot(contains(_secret)));
        expect(printed(), contains('${frame.length} characters'));
      },
    );
  }

  test('an error prints without the URL secret inside the exception', () async {
    await logger.onError(
      SocketClientException(
        message: 'failed',
        exception: Exception('Connection to wss://host.test/ws?token=$_secret'),
      ),
      options(),
    );

    expect(printed(), isNot(contains(_secret)));
    expect(printed(), contains('failed'));
  });

  for (final enabled in [true, false]) {
    test(
      'constructing with enabled: $enabled keeps ansiColorDisabled',
      () async {
        final before = ansiColorDisabled;

        SocketLogInterceptor(enabled: enabled);

        expect(ansiColorDisabled, before);
      },
    );
  }
}
