import 'package:drift/drift.dart';

import '../../domain/entities/sync_item.dart';

part 'app_database.g.dart';

@DataClassName('ContactRow')
class Contacts extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Not unique: DummyJSON answers every create with the same id.
  IntColumn get remoteId => integer().nullable()();
  TextColumn get firstName => text()();
  TextColumn get lastName => text()();
  TextColumn get email => text()();
  TextColumn get phone => text()();
  TextColumn get company => text()();
  TextColumn get jobTitle => text()();
  TextColumn get address => text()();
  TextColumn get city => text()();
  TextColumn get avatarUrl => text().withDefault(const Constant(''))();
  TextColumn get birthDate => text().withDefault(const Constant(''))();

  /// Lower-cased name and email. Built in Dart because SQLite's own case
  /// folding only covers ASCII.
  TextColumn get searchText => text()();

  /// Server rows sort by server id; local ones use `-id` to appear on top.
  IntColumn get sortKey => integer()();
  BoolColumn get createdLocally =>
      boolean().withDefault(const Constant(false))();

  /// Set by any local edit. Server data never overwrites such a row.
  BoolColumn get locallyModified =>
      boolean().withDefault(const Constant(false))();

  /// Tombstone, so a later page fetch cannot bring a deleted contact back.
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
}

/// The sync queue. The unique [contactId] means at most one change per
/// contact: later edits are merged into the waiting entry.
@DataClassName('OperationRow')
class PendingOperations extends Table {
  /// Queue order.
  IntColumn get id => integer().autoIncrement()();
  IntColumn get contactId => integer().unique().references(
    Contacts,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get type => textEnum<OperationType>()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();
  BoolColumn get hasFailed => boolean().withDefault(const Constant(false))();
  BoolColumn get inFlight => boolean().withDefault(const Constant(false))();

  /// Bumped on every merge, to detect edits made while a request was running.
  IntColumn get revision => integer().withDefault(const Constant(0))();
}

@DriftDatabase(tables: [Contacts, PendingOperations])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
