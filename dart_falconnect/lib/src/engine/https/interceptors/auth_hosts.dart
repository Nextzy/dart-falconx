import 'package:dart_falconnect/engine/https/config/auth_config.dart';
import 'package:dart_falconnect/src/engine/https/interceptors/host_key.dart';
import 'package:dio/dio.dart';

/// The host rules of an [AuthConfig]: which requests may carry its token.
extension AuthHosts on AuthConfig {
  /// Throws [ArgumentError] when no host could ever receive the token: an
  /// empty [allowedHosts], an entry of it that is not a bare host name, or,
  /// with [allowedHosts] null, a [baseUrl] with no host.
  void checkHosts(String baseUrl) {
    final hosts = allowedHosts;
    if (hosts == null) {
      if (_hostOf(baseUrl).isEmpty) {
        throw ArgumentError.value(
          baseUrl,
          'baseUrl',
          'has no host, so the token has no host to go to: set '
              'AuthConfig.allowedHosts or a baseUrl with a host',
        );
      }
      return;
    }
    if (hosts.isEmpty) {
      throw ArgumentError.value(
        hosts,
        'allowedHosts',
        'is empty, so no request could carry the token: use null for the '
            'base host',
      );
    }
    for (final host in hosts) {
      if (!isHostKey(host.toLowerCase())) {
        throw ArgumentError.value(
          host,
          'allowedHosts',
          'is not a host name: no scheme, port, or path',
        );
      }
    }
  }

  /// Whether [options] may carry the token: its host is allowed, and it
  /// does not use plain `http` unless [baseUrl] does.
  ///
  /// [baseUrl] is the client's own `dio.options.baseUrl`, never the one on
  /// [options], which a Retrofit API or a caller can set to any host.
  bool allowsToken(RequestOptions options, {required String baseUrl}) {
    final uri = options.uri;
    final host = uri.host;
    if (host.isEmpty) return false;
    final hosts = allowedHosts;
    final isAllowed = hosts == null
        ? host == _hostOf(baseUrl)
        : hosts.any((entry) => entry.toLowerCase() == host);
    if (!isAllowed) return false;
    return uri.scheme != 'http' || Uri.tryParse(baseUrl)?.scheme == 'http';
  }
}

String _hostOf(String url) => Uri.tryParse(url)?.host ?? '';
