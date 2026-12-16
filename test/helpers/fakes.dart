import 'dart:async';

import 'package:contacts_manager/core/network/network_info.dart';
import 'package:contacts_manager/features/contacts/data/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/local/contact_local_data_source.dart';
import 'package:contacts_manager/features/contacts/data/remote/contact_dto.dart';
import 'package:contacts_manager/features/contacts/data/remote/contact_remote_data_source.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';

class MockRemote extends Mock implements ContactRemoteDataSource {}

class FakeNetworkInfo implements NetworkInfo {
  FakeNetworkInfo({this.online = true});

  bool online;
  final _changes = StreamController<bool>.broadcast();

  void setOnline(bool value) {
    online = value;
    _changes.add(value);
  }

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get onStatusChange => _changes.stream;
}

AppDatabase inMemoryDatabase() => AppDatabase(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);

const ada = ContactDetails(
  firstName: 'Ada',
  lastName: 'Lovelace',
  email: 'ada@example.com',
  phone: '+44 20 7946 0958',
);

ContactDto serverContact(int id, {String firstName = 'Server'}) => ContactDto(
  id: id,
  details: ContactDetails(
    firstName: firstName,
    lastName: '$id',
    email: 'user$id@example.com',
    phone: '+1 555 000 0000',
  ),
);

extension LocalReads on ContactLocalDataSource {
  Future<List<Contact>> all() => watchContacts(limit: 100).first;
}

/// Lets fire-and-forget work and stream updates run.
Future<void> pumpAsync() =>
    Future<void>.delayed(const Duration(milliseconds: 20));
