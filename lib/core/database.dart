import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
part 'database.g.dart';

@TableIndex(name: 'timeline', columns: {#createdAt})
@TableIndex(name: 'eligible', columns: {#syncStatus, #nextRetryAt})
@DataClassName('VisitRow')
class Visits extends Table {
  TextColumn get id => text()();
  TextColumn get shopName => text()();
  TextColumn get outcome => text()();
  TextColumn get note => text()();
  TextColumn get photoPath => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  IntColumn get lastAttemptAt => integer().nullable()();
  IntColumn get nextRetryAt => integer().nullable()();
  IntColumn get syncedAt => integer().nullable()();
  TextColumn get lastError => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

class Preferences extends Table {
  TextColumn get name => text()();
  TextColumn get setting => text()();
  @override
  Set<Column> get primaryKey => {name};
}

class Receipts extends Table {
  TextColumn get id => text()();
  TextColumn get payload => text()();
  BlobColumn get photo => blob().nullable()();
  IntColumn get receivedAt => integer()();
  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Visits, Preferences])
class LocalDb extends _$LocalDb {
  LocalDb(QueryExecutor executor) : super(executor);
  LocalDb.file(File file) : super(NativeDatabase.createInBackground(file));
  @override
  int get schemaVersion => 1;
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      throw StateError('Unsupported migration $from to $to');
    },
  );
}

@DriftDatabase(tables: [Receipts])
class RemoteDb extends _$RemoteDb {
  RemoteDb(QueryExecutor executor) : super(executor);
  RemoteDb.file(File file) : super(NativeDatabase.createInBackground(file));
  @override
  int get schemaVersion => 1;
}
