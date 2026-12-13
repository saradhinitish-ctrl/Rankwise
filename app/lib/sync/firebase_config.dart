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
        apiKey: j['apiKey'] as String,
        dbBase: j['databaseUrl'] as String,
        authBase: 'https://identitytoolkit.googleapis.com',
      );

  factory FirebaseConfig.emulator({String project = 'demo-rankwise', String host = '127.0.0.1', int dbPort = 9000, int authPort = 9099}) =>
      FirebaseConfig(apiKey: 'fake-key', dbBase: 'http://$host:$dbPort', authBase: 'http://$host:$authPort/identitytoolkit.googleapis.com', namespace: '$project-default-rtdb');
}
