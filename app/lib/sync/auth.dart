import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'firebase_config.dart';

class AuthException implements Exception {
  AuthException(this.message);
  final String message;
  @override
  String toString() => 'AuthException: $message';
}

/// Anonymous Firebase Auth over REST (4.3). The refresh token is the only thing the caller must persist.
class FirebaseAuthClient {
  FirebaseAuthClient(this.config, {HttpClient? http, DateTime Function()? clock}) : _http = http ?? HttpClient(), _now = clock ?? DateTime.now;
  final FirebaseConfig config;
  final HttpClient _http;
  final DateTime Function() _now;

  String? _uid, _idToken, _refreshToken;
  DateTime _expires = DateTime.fromMillisecondsSinceEpoch(0);
  Future<void>? _inflight;

  String? get uid => _uid;
  String? get refreshToken => _refreshToken;

  /// Restore a previous session from a stored refresh token.
  void restore({required String uid, required String refreshToken}) {
    _uid = uid;
    _refreshToken = refreshToken;
    _idToken = null;
    _expires = DateTime.fromMillisecondsSinceEpoch(0);
  }

  Future<Map<String, dynamic>> _post(String url, Object body, {bool form = false}) async {
    final req = await _http.postUrl(Uri.parse(url));
    if (form) {
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
      req.write(body);
    } else {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    if (res.statusCode != 200) throw AuthException('HTTP ${res.statusCode}: $text');
    return jsonDecode(text) as Map<String, dynamic>;
  }

  Future<void> signUp() async {
    final j = await _post('${config.authBase}/v1/accounts:signUp?key=${config.apiKey}', {'returnSecureToken': true});
    _apply(j['localId'] as String, j['idToken'] as String, j['refreshToken'] as String, int.parse('${j['expiresIn']}'));
  }

  Future<void> _refresh() async {
    final base = config.authBase.contains('127.0.0.1') ? config.authBase.replaceFirst('identitytoolkit.googleapis.com', 'securetoken.googleapis.com') : 'https://securetoken.googleapis.com';
    final j = await _post('$base/v1/token?key=${config.apiKey}', 'grant_type=refresh_token&refresh_token=${Uri.encodeQueryComponent(_refreshToken!)}', form: true);
    _apply(j['user_id'] as String, j['id_token'] as String, j['refresh_token'] as String, int.parse('${j['expires_in']}'));
  }

  void _apply(String uid, String id, String refresh, int expiresInSeconds) {
    _uid = uid;
    _idToken = id;
    _refreshToken = refresh;
    _expires = _now().add(Duration(seconds: expiresInSeconds));
  }

  /// A valid ID token; refreshes 5 minutes before the 1-hour expiry (4.3). Concurrent callers share one refresh.
  Future<String> token() async {
    if (_refreshToken == null) await (_inflight ??= signUp().whenComplete(() => _inflight = null));
    if (_idToken == null || _now().isAfter(_expires.subtract(const Duration(minutes: 5)))) {
      await (_inflight ??= _refresh().whenComplete(() => _inflight = null));
    }
    return _idToken!;
  }

  void close() => _http.close(force: true);
}
