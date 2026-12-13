import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'db.g.dart';

/// Every answer the learner submits. Analytics, streaks and proficiency are computed only from these (6.5).
class Attempts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get questionId => text()();
  TextColumn get unitId => text()();
  BoolColumn get correct => boolean()();
  IntColumn get timeMs => integer()();
  IntColumn get at => integer()(); // ms since epoch, local device clock
  TextColumn get mode => text()(); // practice, daily, diagnostic, mock
  TextColumn get answer => text().withDefault(const Constant(''))();
}

class Bookmarks extends Table {
  TextColumn get questionId => text()();
  IntColumn get at => integer()();
  @override
  Set<Column> get primaryKey => {questionId};
}

/// SM-2 schedule for wrong and bookmarked questions (6.7).
class Reviews extends Table {
  TextColumn get questionId => text()();
  RealColumn get ease => real().withDefault(const Constant(2.5))();
  IntColumn get interval => integer().withDefault(const Constant(0))(); // days
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get dueDay => integer()(); // local day index
  @override
  Set<Column> get primaryKey => {questionId};
}

class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('MockRecord')
class MockResults extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get mockId => text()();
  IntColumn get startedAt => integer()();
  IntColumn get finishedAt => integer()();
  IntColumn get score => integer()();
  IntColumn get maxScore => integer()();
  TextColumn get detail => text()(); // JSON: per-question answer, status, time
}

/// Practice database `p.db` (plain SQLite; 4.2).
@DriftDatabase(tables: [Attempts, Bookmarks, Reviews, Settings, MockResults])
class PracticeDb extends _$PracticeDb {
  PracticeDb(super.e);

  factory PracticeDb.memory() => PracticeDb(NativeDatabase.memory());

  static Future<PracticeDb> open() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return PracticeDb(NativeDatabase.createInBackground(File(p.join(dir.path, 'p.db'))));
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement('CREATE INDEX attempts_at ON attempts (at)');
          await customStatement('CREATE INDEX attempts_unit ON attempts (unit_id)');
        },
      );

  Future<String?> setting(String key) async =>
      (await (select(settings)..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setSetting(String key, String value) =>
      into(settings).insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));
}
