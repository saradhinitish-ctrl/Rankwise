import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'auth.dart';
import 'firebase_config.dart';

const serverTimestamp = {'.sv': 'timestamp'};

class RtdbException implements Exception {
  RtdbException(this.status, this.body, {this.where = ''});
  final int status;
  final String body;

  /// Method and path (no query, so never a token).
  final String where;
  @override
  String toString() => 'RtdbException($status) $where: $body';
}

/// Realtime Database over REST (4.3): reads and writes, multi-path PATCH, push ids, streaming.
class Rtdb {
  Rtdb(this.config, this.auth, {HttpClient? http, this.connectTimeout = const Duration(seconds: 15), this.idleTimeout = const Duration(seconds: 75), this.requestTimeout = const Duration(seconds: 30)}) : _http = http ?? HttpClient();

  /// A stream that yields no bytes (not even Firebase's 30 s keep-alive) for [idleTimeout] is torn down and reconnected.
  final Duration connectTimeout, idleTimeout, requestTimeout;
  final FirebaseConfig config;
  final FirebaseAuthClient auth;
  final HttpClient _http;
  int bytesDown = 0; // counted for the usage meter (9.8)
  final Set<_LiveStream> _liveStreams = {};
  int reconnects = 0;
  String? lastStreamError;

  Future<Uri> _uri(String path, [Map<String, String> extra = const {}]) async {
    final t = await auth.token();
    final q = {if (config.namespace != null) 'ns': config.namespace!, 'auth': t, ...extra};
    final p = path.isEmpty || path == '/' ? '' : (path.startsWith('/') ? path : '/$path');
    return Uri.parse('${config.dbBase}${p.isEmpty ? '/' : p}.json').replace(queryParameters: q);
  }

  Future<dynamic> _send(String method, String path, [Object? body, Map<String, String> q = const {}]) async {
    final req = await _http.openUrl(method, await _uri(path, q));
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final List<int> bytes;
    final HttpClientResponse res;
    try {
      res = await req.close().timeout(requestTimeout);
      bytes = await res.fold<List<int>>([], (a, b) => a..addAll(b)).timeout(requestTimeout);
    } on TimeoutException {
      req.abort();
      rethrow;
    }
    bytesDown += bytes.length;
    final text = utf8.decode(bytes);
    if (res.statusCode >= 300) throw RtdbException(res.statusCode, text, where: '$method /$path');
    return text.isEmpty ? null : jsonDecode(text);
  }

  Future<dynamic> get(String path, {Map<String, String> query = const {}}) => _send('GET', path, null, query);
  Future<void> put(String path, Object? value) => _send('PUT', path, value);
  Future<void> delete(String path) => _send('DELETE', path);

  /// Multi-path write: keys are paths relative to the root, values are the new data (null deletes). Atomic.
  Future<void> multi(Map<String, Object?> updates) => _send('PATCH', '', updates);

  /// Push-id style key: time-ordered, collision-safe across devices.
  static final _rnd = Random.secure();
  static const _chars = '-0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyz';
  static int _lastPushTime = 0;
  static List<int> _lastRandom = List.filled(12, 0);

  /// Like Firebase's own push ids: within one millisecond (or if the clock steps back) the random part counts up, so
  /// ids made one after another on a device always sort in the order they were made.
  static String pushId([DateTime? now]) {
    var t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    if (now == null && t <= _lastPushTime) {
      t = _lastPushTime;
      var i = 11;
      while (i >= 0 && _lastRandom[i] == 63) {
        _lastRandom[i] = 0;
        i--;
      }
      if (i >= 0) _lastRandom[i]++;
    } else if (now == null) {
      _lastPushTime = t;
      _lastRandom = List.generate(12, (_) => _rnd.nextInt(64));
      _lastRandom[0] &= 31; // leaves room to count up
    }
    final rand = now == null ? _lastRandom : List.generate(12, (_) => _rnd.nextInt(64));
    final ts = List<String>.filled(8, '');
    for (var i = 7; i >= 0; i--) {
      ts[i] = _chars[t % 64];
      t ~/= 64;
    }
    return ts.join() + rand.map((c) => _chars[c]).join();
  }

  /// Server-sent events stream of one path. Emits the whole subtree after each event. Reconnects with
  /// backoff 1, 2, 4... up to 30 s plus jitter, and with a fresh token after `auth_revoked` or `cancel`.
  Stream<dynamic> stream(String path) {
    late StreamController<dynamic> c;
    var stop = false;
    HttpClientRequest? current;
    Future<void> run() async {
      var backoff = 1;
      while (!stop) {
        try {
          final req = await _http.getUrl(await _uri(path));
          current = req;
          req.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
          req.followRedirects = true;
          final res = await req.close().timeout(connectTimeout);
          if (res.statusCode != 200) throw RtdbException(res.statusCode, await res.transform(utf8.decoder).join());
          backoff = 1;
          dynamic tree;
          String? event;
          final finished = Completer<void>();
          late final StreamSubscription<String> sub;
          sub = res.timeout(idleTimeout).transform(utf8.decoder).transform(const LineSplitter()).listen(
            (line) {
              bytesDown += line.length + 1;
              if (line.startsWith('event:')) {
                event = line.substring(6).trim();
              } else if (line.startsWith('data:')) {
                final data = line.substring(5).trim();
                if (event == 'put' || event == 'patch') {
                  final j = jsonDecode(data) as Map<String, dynamic>;
                  tree = _apply(tree, j['path'] as String, j['data'], merge: event == 'patch');
                  if (!c.isClosed) c.add(tree);
                } else if (event == 'cancel' || event == 'auth_revoked') {
                  sub.cancel();
                  if (!finished.isCompleted) finished.complete(); // reconnect with a fresh token
                }
              }
            },
            onError: (Object e) {
              if (!finished.isCompleted) finished.completeError(e);
            },
            onDone: () {
              if (!finished.isCompleted) finished.complete();
            },
            cancelOnError: true,
          );
          final entry = _LiveStream(sub, finished);
          _liveStreams.add(entry);
          try {
            await finished.future;
          } finally {
            _liveStreams.remove(entry);
            await sub.cancel();
          }
        } catch (e) {
          if (stop) break;
          lastStreamError = e.toString(); // a 401 or a timeout both end in a reconnect with a fresh token
          reconnects++;
        }
        current?.abort();
        if (stop) break;
        await Future<void>.delayed(Duration(milliseconds: backoff * 1000 + _rnd.nextInt(400)));
        backoff = min(backoff * 2, 30);
      }
    }

    c = StreamController<dynamic>(
      onListen: () => unawaited(run()),
      onCancel: () {
        stop = true;
        current?.abort();
      },
    );
    return c.stream;
  }

  /// Test hook: abort the live connection of every stream to simulate a network drop.
  void dropConnections() {
    for (final e in _liveStreams.toList()) {
      e.drop();
    }
  }

  static dynamic _apply(dynamic tree, String path, dynamic data, {required bool merge}) {
    final parts = path.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) {
      if (merge && tree is Map && data is Map) {
        final out = Map<String, dynamic>.from(tree);
        data.forEach((k, v) => v == null ? out.remove(k) : out[k as String] = v);
        return out.isEmpty ? null : out;
      }
      return data;
    }
    final out = tree is Map ? Map<String, dynamic>.from(tree) : <String, dynamic>{};
    final head = parts.first;
    final rest = '/${parts.skip(1).join('/')}';
    final child = _apply(out[head], rest, data, merge: merge);
    if (child == null) {
      out.remove(head);
    } else {
      out[head] = child;
    }
    return out.isEmpty ? null : out;
  }

  void close() => _http.close(force: true);
}

class _LiveStream {
  _LiveStream(this.sub, this.finished);
  final StreamSubscription<String> sub;
  final Completer<void> finished;
  void drop() {
    sub.cancel();
    if (!finished.isCompleted) finished.completeError(const SocketException('connection dropped'));
  }
}
