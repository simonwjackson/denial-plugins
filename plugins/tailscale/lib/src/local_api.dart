import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Where tailscaled listens on Linux, as the `tailscale` command finds it.
const defaultTailscaledSocket = '/var/run/tailscale/tailscaled.sock';

/// The host name tailscaled expects on its socket.
const _host = 'local-tailscaled.sock';
const _timeout = Duration(seconds: 5);

/// An open `watch-ipn-bus` stream.
final class IpnBus {
  IpnBus._(this._client, this.notifications);

  final HttpClient _client;

  /// Each notification tailscaled sends. A field it leaves unchanged is
  /// null. The stream ends when tailscaled closes it or goes away.
  final Stream<Map<String, Object?>> notifications;

  /// Ends the stream and its connection.
  void close() => _client.close(force: true);
}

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

  /// `GET /localapi/v0/watch-ipn-bus?mask=[mask]`: tailscaled's stream of
  /// notifications, one JSON object a line, open until [IpnBus.close] or
  /// until tailscaled ends it. It waits on the socket and wakes nothing
  /// while nothing changes.
  Future<IpnBus> watchIpnBus({required int mask}) async {
    final client = _client();
    try {
      final request = await client
          .getUrl(
            Uri.parse('http://$_host/localapi/v0/watch-ipn-bus?mask=$mask'),
          )
          .timeout(_timeout);
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        final text = await response.transform(utf8.decoder).join();
        throw LocalApiFailed('${response.statusCode} ${text.trim()}');
      }
      return IpnBus._(
        client,
        response
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .where((line) => line.trim().isNotEmpty)
            .map(
              (line) => switch (jsonDecode(line)) {
                final Map<String, Object?> notify => notify,
                _ => const <String, Object?>{},
              },
            ),
      );
    } on Object catch (error) {
      client.close(force: true);
      if (error is SocketException) throw LocalApiFailed(error.message);
      if (error is TimeoutException) throw const LocalApiFailed('no answer');
      rethrow;
    }
  }

  HttpClient _client() => HttpClient()
    ..connectionFactory = (_, _, _) => Socket.startConnect(
      InternetAddress(socket, type: InternetAddressType.unix),
      0,
    );

  Future<Map<String, Object?>> _send(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final client = _client();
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
