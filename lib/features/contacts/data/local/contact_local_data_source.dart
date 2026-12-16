import 'package:drift/drift.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_item.dart';
import '../remote/contact_dto.dart';
import 'app_database.dart';

/// A snapshot of a queued change, taken at the moment it is sent.
class PendingChange {
  const PendingChange({
    required this.contactId,
    required this.type,
    required this.revision,
    required this.attempts,
    required this.details,
    required this.createdLocally,
    this.remoteId,
  });

  final int contactId;
  final OperationType type;
  final int revision;
  final int attempts;
  final ContactDetails details;
  final bool createdLocally;
  final int? remoteId;
}

/// All database access. Every method that touches both a contact and its queue
/// entry runs in a transaction, so the two can never disagree.
class ContactLocalDataSource {
  ContactLocalDataSource(this._db);

  final AppDatabase _db;

  $ContactsTable get _contacts => _db.contacts;
  $PendingOperationsTable get _operations => _db.pendingOperations;

  // Reads

  Stream<List<Contact>> watchContacts({required int limit}) =>
      _watchVisible(limit: limit);

  Stream<List<Contact>> watchSearch(String query) {
    final needle = query.toLowerCase();
    return _watchVisible(
      filter: FunctionCallExpression<int>('instr', [
        _contacts.searchText,
        Variable<String>(needle),
      ]).isBiggerThanValue(0),
    );
  }

  Stream<Contact?> watchContact(int id) =>
      _watchVisible(filter: _contacts.id.equals(id))
          .map((contacts) => contacts.firstOrNull);

  Stream<List<Contact>> _watchVisible({Expression<bool>? filter, int? limit}) {
    final query = _db.select(_contacts).join([
      leftOuterJoin(_operations, _operations.contactId.equalsExp(_contacts.id)),
    ]);
    query.where(_contacts.isDeleted.equals(false));
    if (filter != null) query.where(filter);
    query.orderBy([
      OrderingTerm.asc(_contacts.sortKey),
      OrderingTerm.asc(_contacts.id),
    ]);
    if (limit != null) query.limit(limit);

    return query.watch().map(
      (rows) => [
        for (final row in rows)
          _toContact(
            row.readTable(_contacts),
            row.readTableOrNull(_operations),
          ),
      ],
    );
  }

  Stream<List<SyncItem>> watchQueue() {
    final query = _db.select(_operations).join([
      innerJoin(_contacts, _contacts.id.equalsExp(_operations.contactId)),
    ])..orderBy([OrderingTerm.asc(_operations.id)]);

    return query.watch().map(
      (rows) => [
        for (final row in rows)
          _toSyncItem(row.readTable(_contacts), row.readTable(_operations)),
      ],
    );
  }

  Future<int?> remoteIdToRefresh(int id) async {
    final row = await _findContact(id);
    if (row == null || row.createdLocally || row.locallyModified) return null;
    return row.remoteId;
  }

  // Server data

  /// Inserts or updates server records, leaving locally changed rows alone.
  Future<void> cacheRemote(List<ContactDto> records) {
    return _db.transaction(() async {
      for (final record in records) {
        final existing =
            await (_db.select(_contacts)..where(
                  (c) =>
                      c.remoteId.equals(record.id) &
                      c.createdLocally.equals(false),
                ))
                .getSingleOrNull();
        if (existing != null &&
            (existing.locallyModified || existing.isDeleted)) {
          continue;
        }
        final companion = _detailsCompanion(record.details).copyWith(
          remoteId: Value(record.id),
          avatarUrl: Value(record.avatarUrl),
          birthDate: Value(record.birthDate),
          sortKey: Value(record.id),
        );
        if (existing == null) {
          await _db.into(_contacts).insert(companion);
        } else {
          await _updateContact(existing.id, companion);
        }
      }
    });
  }

  // User changes

  Future<int> insertLocal(ContactDetails details) {
    return _db.transaction(() async {
      final id = await _db
          .into(_contacts)
          .insert(
            _detailsCompanion(details).copyWith(
              createdLocally: const Value(true),
              locallyModified: const Value(true),
              sortKey: const Value(0),
            ),
          );
      await _updateContact(id, ContactsCompanion(sortKey: Value(-id)));
      await _enqueue(id, OperationType.create);
      return id;
    });
  }

  Future<void> updateLocal(int id, ContactDetails details) {
    return _db.transaction(() async {
      final row = await _findContact(id);
      if (row == null || row.isDeleted) throw const NotFoundFailure();

      await _updateContact(
        id,
        _detailsCompanion(details).copyWith(locallyModified: const Value(true)),
      );
      final operation = await _findOperation(id);
      // An unsent create stays a create; it will carry the new values.
      await _enqueue(id, operation?.type ?? OperationType.update);
    });
  }

  Future<void> deleteLocal(int id) {
    return _db.transaction(() async {
      final row = await _findContact(id);
      if (row == null || row.isDeleted) return;

      final operation = await _findOperation(id);
      final neverSent =
          operation?.type == OperationType.create && !operation!.inFlight;
      if (neverSent) {
        // The server has never heard of it, so there is nothing to send.
        await _purge(id);
        return;
      }
      await _updateContact(id, const ContactsCompanion(isDeleted: Value(true)));
      await _enqueue(id, OperationType.delete);
    });
  }

  // Sync queue

  /// Ids of changes that may be sent at [now], oldest first.
  Future<List<int>> dueContactIds(DateTime now) async {
    final query = _db.select(_operations)
      ..where(
        (o) =>
            o.hasFailed.equals(false) &
            (o.nextAttemptAt.isNull() |
                o.nextAttemptAt.isSmallerOrEqualValue(now)),
      )
      ..orderBy([(o) => OrderingTerm.asc(o.id)]);
    return [for (final row in await query.get()) row.contactId];
  }

  Future<DateTime?> earliestRetryAt() async {
    final query = _db.select(_operations)
      ..where((o) => o.hasFailed.equals(false) & o.nextAttemptAt.isNotNull())
      ..orderBy([(o) => OrderingTerm.asc(o.nextAttemptAt)])
      ..limit(1);
    return (await query.getSingleOrNull())?.nextAttemptAt;
  }

  /// Marks a change as being sent and returns what to send, or null if it was
  /// removed in the meantime.
  Future<PendingChange?> claim(int contactId) {
    return _db.transaction(() async {
      final operation = await _findOperation(contactId);
      final row = await _findContact(contactId);
      if (operation == null || row == null) return null;

      await _updateOperation(
        contactId,
        const PendingOperationsCompanion(inFlight: Value(true)),
      );
      return PendingChange(
        contactId: contactId,
        type: operation.type,
        revision: operation.revision,
        attempts: operation.attempts,
        details: _toDetails(row),
        createdLocally: row.createdLocally,
        remoteId: row.remoteId,
      );
    });
  }

  /// The server accepted [change].
  Future<void> complete(PendingChange change, {int? newRemoteId}) {
    return _db.transaction(() async {
      if (newRemoteId != null) {
        await _updateContact(
          change.contactId,
          ContactsCompanion(remoteId: Value(newRemoteId)),
        );
      }
      final operation = await _findOperation(change.contactId);
      if (operation == null) return;

      if (operation.revision == change.revision) {
        await _removeOperation(change.contactId);
        // Server records keep their tombstone: DummyJSON does not really
        // delete them, so the next fetch would bring them back.
        if (change.type == OperationType.delete && change.createdLocally) {
          await _purge(change.contactId);
        }
        return;
      }
      // The user changed the contact while the request was running.
      await _updateOperation(
        change.contactId,
        PendingOperationsCompanion(
          inFlight: const Value(false),
          type: Value(
            operation.type == OperationType.create
                ? OperationType.update
                : operation.type,
          ),
        ),
      );
    });
  }

  /// [change] could not be sent.
  Future<void> recordFailure(
    PendingChange change, {
    required String error,
    required int attempts,
    required bool hasFailed,
    DateTime? nextAttemptAt,
  }) {
    return _db.transaction(() async {
      final operation = await _findOperation(change.contactId);
      if (operation == null) return;

      // Deleted while its create was failing: nothing exists on the server.
      if (change.type == OperationType.create &&
          operation.type == OperationType.delete) {
        await _purge(change.contactId);
        return;
      }
      // A newer edit already reset the retry state; only release the claim.
      final superseded = operation.revision != change.revision;
      await _updateOperation(
        change.contactId,
        superseded
            ? const PendingOperationsCompanion(inFlight: Value(false))
            : PendingOperationsCompanion(
                inFlight: const Value(false),
                attempts: Value(attempts),
                hasFailed: Value(hasFailed),
                lastError: Value(error),
                nextAttemptAt: Value(nextAttemptAt),
              ),
      );
    });
  }

  /// Releases claims left behind if the app was killed mid-request.
  Future<void> releaseClaims() => _db
      .update(_operations)
      .write(const PendingOperationsCompanion(inFlight: Value(false)));

  Future<void> clearBackoff() => _db
      .update(_operations)
      .write(const PendingOperationsCompanion(nextAttemptAt: Value(null)));

  Future<void> resetFailed(int contactId) => _updateOperation(
    contactId,
    const PendingOperationsCompanion(
      hasFailed: Value(false),
      attempts: Value(0),
      nextAttemptAt: Value(null),
    ),
  );

  /// Gives up on a failed change.
  Future<void> discard(int contactId) {
    return _db.transaction(() async {
      final operation = await _findOperation(contactId);
      if (operation == null || !operation.hasFailed) return;

      if (operation.type == OperationType.create) {
        await _purge(contactId);
        return;
      }
      await _removeOperation(contactId);
      await _updateContact(
        contactId,
        const ContactsCompanion(
          isDeleted: Value(false),
          locallyModified: Value(false),
        ),
      );
    });
  }

  // Helpers

  Future<ContactRow?> _findContact(int id) =>
      (_db.select(_contacts)..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<OperationRow?> _findOperation(int contactId) => (_db.select(
    _operations,
  )..where((o) => o.contactId.equals(contactId))).getSingleOrNull();

  Future<void> _updateContact(int id, ContactsCompanion changes) =>
      (_db.update(_contacts)..where((c) => c.id.equals(id))).write(changes);

  Future<void> _updateOperation(
    int contactId,
    PendingOperationsCompanion changes,
  ) => (_db.update(
    _operations,
  )..where((o) => o.contactId.equals(contactId))).write(changes);

  Future<void> _removeOperation(int contactId) => (_db.delete(
    _operations,
  )..where((o) => o.contactId.equals(contactId))).go();

  /// Removes the contact; its queue entry goes with it (cascade).
  Future<void> _purge(int id) =>
      (_db.delete(_contacts)..where((c) => c.id.equals(id))).go();

  /// Adds a queue entry, or merges into the existing one with fresh retries.
  Future<void> _enqueue(int contactId, OperationType type) async {
    final existing = await _findOperation(contactId);
    if (existing == null) {
      await _db
          .into(_operations)
          .insert(
            PendingOperationsCompanion.insert(contactId: contactId, type: type),
          );
      return;
    }
    await _updateOperation(
      contactId,
      PendingOperationsCompanion(
        type: Value(type),
        revision: Value(existing.revision + 1),
        attempts: const Value(0),
        hasFailed: const Value(false),
        lastError: const Value(null),
        nextAttemptAt: const Value(null),
      ),
    );
  }

  ContactsCompanion _detailsCompanion(ContactDetails d) => ContactsCompanion(
    firstName: Value(d.firstName),
    lastName: Value(d.lastName),
    email: Value(d.email),
    phone: Value(d.phone),
    company: Value(d.company),
    jobTitle: Value(d.jobTitle),
    address: Value(d.address),
    city: Value(d.city),
    searchText: Value('${d.fullName}\n${d.email}'.toLowerCase()),
  );

  ContactDetails _toDetails(ContactRow row) => ContactDetails(
    firstName: row.firstName,
    lastName: row.lastName,
    email: row.email,
    phone: row.phone,
    company: row.company,
    jobTitle: row.jobTitle,
    address: row.address,
    city: row.city,
  );

  Contact _toContact(ContactRow row, OperationRow? operation) => Contact(
    id: row.id,
    details: _toDetails(row),
    avatarUrl: row.avatarUrl,
    birthDate: row.birthDate,
    syncStatus: operation == null
        ? SyncStatus.synced
        : operation.hasFailed
        ? SyncStatus.failed
        : SyncStatus.pending,
  );

  SyncItem _toSyncItem(ContactRow row, OperationRow operation) => SyncItem(
    contactId: row.id,
    contactName: _toDetails(row).fullName,
    type: operation.type,
    attempts: operation.attempts,
    hasFailed: operation.hasFailed,
    lastError: operation.lastError,
    nextAttemptAt: operation.nextAttemptAt,
  );
}
