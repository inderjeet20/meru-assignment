import 'dart:async';

import '../../../../core/error/failures.dart';
import '../../domain/entities/contact.dart';
import '../../domain/repositories/contact_repository.dart';
import '../local/contact_local_data_source.dart';
import '../remote/contact_remote_data_source.dart';

class ContactRepositoryImpl implements ContactRepository {
  ContactRepositoryImpl({
    required this._local,
    required this._remote,
    required this._onLocalChange,
  });

  final ContactLocalDataSource _local;
  final ContactRemoteDataSource _remote;

  /// Starts a sync. Never awaited: saving must not wait for the network.
  final Future<void> Function() _onLocalChange;

  @override
  Stream<List<Contact>> watchContacts({required int limit}) =>
      _local.watchContacts(limit: limit);

  @override
  Stream<List<Contact>> watchSearch(String query) => _local.watchSearch(query);

  @override
  Stream<Contact?> watchContact(int id) => _local.watchContact(id);

  @override
  Future<bool> fetchPage(int page, {required int pageSize}) async {
    final skip = (page - 1) * pageSize;
    final result = await _remote.fetchPage(limit: pageSize, skip: skip);
    await _local.cacheRemote(result.contacts);
    return skip + result.contacts.length < result.total;
  }

  @override
  Future<void> searchRemote(String query) async {
    try {
      await _local.cacheRemote(await _remote.search(query));
    } on CancelledFailure {
      // A newer search replaced this one.
    }
  }

  @override
  Future<void> refreshContact(int id) async {
    final remoteId = await _local.remoteIdToRefresh(id);
    if (remoteId == null) return;
    await _local.cacheRemote([await _remote.fetchOne(remoteId)]);
  }

  @override
  Future<int> createContact(ContactDetails details) async {
    final id = await _local.insertLocal(details);
    unawaited(_onLocalChange());
    return id;
  }

  @override
  Future<void> updateContact(int id, ContactDetails details) async {
    await _local.updateLocal(id, details);
    unawaited(_onLocalChange());
  }

  @override
  Future<void> deleteContact(int id) async {
    await _local.deleteLocal(id);
    unawaited(_onLocalChange());
  }
}
