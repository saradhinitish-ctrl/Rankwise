import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/sync/firebase_config.dart';

void main() {
  const key = 'AIzaSyTEST0123456789abcdefghijklmnopqrs';
  const db = 'https://rankwiser-e143e-default-rtdb.asia-southeast1.firebasedatabase.app';

  test('clean config', () {
    final c = FirebaseConfig.parse('{"apiKey": "$key", "databaseUrl": "$db"}')!;
    expect(c.apiKey, key);
    expect(c.dbBase, db);
  });

  test('config damaged by a paste (line break, stray colon, trailing slash) still reads', () {
    final c = FirebaseConfig.parse('{ "apiKey": "$key", "databaseUrl": "$db/\n:" }')!;
    expect(c.apiKey, key);
    expect(c.dbBase, db);
  });

  test('empty or keyless config is not set up', () {
    expect(FirebaseConfig.parse(''), isNull);
    expect(FirebaseConfig.parse('{}'), isNull);
    expect(FirebaseConfig.parse('{"databaseUrl": "$db"}'), isNull);
  });
}
