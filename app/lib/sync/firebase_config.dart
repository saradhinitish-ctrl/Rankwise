/// Where Firebase lives. Production values come from app/config/firebase.json (not secret, 27.3);
/// tests point the same client at the local emulators.
class FirebaseConfig {
  const FirebaseConfig({required this.apiKey, required this.dbBase, required this.authBase, this.namespace});

  final String apiKey;

  /// e.g. `https://DB.asia-southeast1.firebasedatabase.app` or `http://127.0.0.1:9000`
  final String dbBase;

  /// e.g. https://identitytoolkit.googleapis.com  or  http://127.0.0.1:9099/identitytoolkit.googleapis.com
  final String authBase;

  /// Emulator only: the `ns` query parameter.
  final String? namespace;

  factory FirebaseConfig.fromJson(Map<String, dynamic> j) => FirebaseConfig(
        apiKey: (j['apiKey'] as String).trim(),
        dbBase: _cleanBase(j['databaseUrl'] as String),
        authBase: 'https://identitytoolkit.googleapis.com',
      );

  /// Reads config/firebase.json even when a copy-paste damaged it (line breaks or stray characters inside a value,
  /// a trailing slash): the key and the database address are picked out by shape. Null when either is missing,
  /// which the app shows as "not set up".
  static FirebaseConfig? parse(String raw) {
    final key = RegExp(r'AIza[0-9A-Za-z_\-]{30,}').firstMatch(raw)?.group(0);
    final url = RegExp(r'https://[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.(?:firebasedatabase\.app|firebaseio\.com)').firstMatch(raw)?.group(0);
    if (key == null || url == null) return null;
    return FirebaseConfig(apiKey: key, dbBase: url, authBase: 'https://identitytoolkit.googleapis.com');
  }

  static String _cleanBase(String u) {
    var s = u.trim();
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  factory FirebaseConfig.emulator({String project = 'demo-rankwise', String host = '127.0.0.1', int dbPort = 9000, int authPort = 9099}) =>
      FirebaseConfig(apiKey: 'fake-key', dbBase: 'http://$host:$dbPort', authBase: 'http://$host:$authPort/identitytoolkit.googleapis.com', namespace: '$project-default-rtdb');
}
