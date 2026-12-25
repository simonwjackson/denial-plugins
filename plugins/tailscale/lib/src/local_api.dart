import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Where tailscaled listens on Linux, as the `tailscale` command finds it.
const defaultTailscaledSocket = '/var/run/tailscale/tailscaled.sock';

/// The host name tailscaled expects on its socket.
const _host = 'local-tailscaled.sock';
const _timeout = Duration(seconds: 5);

/// tailscaled turned a change away: this user is not root and not its
/// operator (`tailscale set --operator=USER`).
final class LocalApiRefused implements Exception {
  const LocalApiRefused(this.message);

  final String message;

  @override
  String toString() => 'tailscaled refused: $message';
}

/// tailscaled answered with an error, or did not answer.
final class LocalApiFailed implements Exception {
  const LocalApiFailed(this.message);

  final String message;

  @override
  String toString() => 'tailscaled: $message';
}

/// tailscaled's local API on its Unix socket: what `tailscale status` and
/// `tailscale set` use. Each call opens its own connection and closes it.
final class LocalApi {
  const LocalApi({this.socket = defaultTailscaledSocket});

  final String socket;

  /// `GET /localapi/v0/status`: the node, its peers and the exit node in use.
  Future<Map<String, Object?>> status() => _send('GET', 'status');

  /// `GET /localapi/v0/prefs`: what the user asked for.
  Future<Map<String, Object?>> prefs() => _send('GET', 'prefs');

  /// `PATCH /localapi/v0/prefs` with masked prefs: only the fields whose
  /// `<Name>Set` is true change.
  Future<Map<String, Object?>> editPrefs(Map<String, Object?> masked) =>
      _send('PATCH', 'prefs', masked);

  Future<Map<String, Object?>> _send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final client = HttpClient()
      ..connectionFactory = (_, _, _) => Socket.startConnect(
        InternetAddress(socket, type: InternetAddressType.unix),
        0,
      );
    try {
      final request = await client
          .openUrl(method, Uri.parse('http://$_host/localapi/v0/$path'))
          .timeout(_timeout);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(_timeout);
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);
      if (response.statusCode == HttpStatus.forbidden) {
        throw LocalApiRefused(text.trim());
      }
      if (response.statusCode != HttpStatus.ok) {
        throw LocalApiFailed('${response.statusCode} ${text.trim()}');
      }
      return switch (jsonDecode(text)) {
        final Map<String, Object?> json => json,
        _ => throw const LocalApiFailed('the answer is not a JSON object'),
      };
    } on SocketException catch (error) {
      throw LocalApiFailed(error.message);
    } on TimeoutException {
      throw const LocalApiFailed('no answer');
    } finally {
      client.close(force: true);
    }
  }
}
