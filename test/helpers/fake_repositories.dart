import 'dart:async';

import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_item.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contact_repository.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/sync_repository.dart';

/// In-memory stand-in that records calls, for UI tests.
class FakeContactRepository implements ContactRepository {
  final contacts = <Contact>[];
  final requestedPages = <int>[];
  final remoteSearches = <String>[];
  final created = <ContactDetails>[];

  /// Replaced by tests to fail or stall requests.
  Future<bool> Function(int page) onFetchPage = (_) async => false;
  Future<void> Function(String query) onSearch = (_) async {};
  Future<void> Function() onCreate = () async {};

  final _listeners = <void Function()>{};

  void add(Contact contact) {
    contacts.add(contact);
    _notify();
  }

  void _notify() {
    for (final listener in _listeners.toList()) {
      listener();
    }
  }

  Stream<T> _watch<T>(T Function() read) {
    late final StreamController<T> controller;
    void emit() => controller.add(read());
    controller = StreamController<T>(
      onListen: () {
        _listeners.add(emit);
        emit();
      },
      onCancel: () => _listeners.remove(emit),
    );
    return controller.stream;
  }

  @override
  Stream<List<Contact>> watchContacts({required int limit}) =>
      _watch(() => contacts.take(limit).toList());

  @override
  Stream<List<Contact>> watchSearch(String query) => _watch(
    () => contacts
        .where(
          (c) => c.details.fullName.toLowerCase().contains(query.toLowerCase()),
        )
        .toList(),
  );

  @override
  Stream<Contact?> watchContact(int id) =>
      _watch(() => contacts.where((c) => c.id == id).firstOrNull);

  @override
  Future<bool> fetchPage(int page, {required int pageSize}) {
    requestedPages.add(page);
    return onFetchPage(page);
  }

  @override
  Future<void> searchRemote(String query) {
    remoteSearches.add(query);
    return onSearch(query);
  }

  @override
  Future<void> refreshContact(int id) async {}

  @override
  Future<int> createContact(ContactDetails details) async {
    created.add(details);
    await onCreate();
    final id = contacts.length + 1;
    add(Contact(id: id, details: details, syncStatus: SyncStatus.pending));
    return id;
  }

  @override
  Future<void> updateContact(int id, ContactDetails details) async {}

  @override
  Future<void> deleteContact(int id) async {
    contacts.removeWhere((c) => c.id == id);
    _notify();
  }
}

class FakeSyncRepository implements SyncRepository {
  @override
  Stream<List<SyncItem>> watchQueue() => Stream.value(const []);

  @override
  Future<void> syncNow() async {}

  @override
  Future<void> retry(int contactId) async {}

  @override
  Future<void> discard(int contactId) async {}
}

Contact contact(int id, {String? firstName}) => Contact(
  id: id,
  details: ContactDetails(
    firstName: firstName ?? 'Person',
    lastName: '$id',
    email: 'p$id@example.com',
    phone: '+1 555 000 0000',
  ),
);
