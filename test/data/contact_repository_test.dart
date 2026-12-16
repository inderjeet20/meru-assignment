import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/features/contacts/data/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/local/contact_local_data_source.dart';
import 'package:contacts_manager/features/contacts/data/repositories/contact_repository_impl.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fakes.dart';

void main() {
  late AppDatabase database;
  late ContactLocalDataSource local;
  late MockRemote remote;
  late ContactRepositoryImpl repository;
  late int syncRequests;

  setUp(() {
    database = inMemoryDatabase();
    local = ContactLocalDataSource(database);
    remote = MockRemote();
    syncRequests = 0;
    repository = ContactRepositoryImpl(
      local: local,
      remote: remote,
      onLocalChange: () async => syncRequests++,
    );
  });

  tearDown(() => database.close());

  void stubPage(List<int> ids, {int total = 100, String name = 'Server'}) {
    when(
      () => remote.fetchPage(
        limit: any(named: 'limit'),
        skip: any(named: 'skip'),
      ),
    ).thenAnswer(
      (_) async => (
        contacts: [for (final id in ids) serverContact(id, firstName: name)],
        total: total,
      ),
    );
  }

  Future<List<OperationType>> queuedTypes() async => [
    for (final item in await local.watchQueue().first) item.type,
  ];

  group('reading', () {
    test('fetchPage asks for the right slice and caches it', () async {
      stubPage([3, 4], total: 4);

      final hasMore = await repository.fetchPage(2, pageSize: 2);

      verify(() => remote.fetchPage(limit: 2, skip: 2)).called(1);
      expect(hasMore, isFalse);
      expect((await local.all()).map((c) => c.details.lastName), ['3', '4']);
    });

    test(
      'first run offline surfaces the failure with an empty cache',
      () async {
        when(
          () => remote.fetchPage(
            limit: any(named: 'limit'),
            skip: any(named: 'skip'),
          ),
        ).thenThrow(const NetworkFailure());

        await expectLater(
          repository.fetchPage(1, pageSize: 20),
          throwsA(isA<NetworkFailure>()),
        );
        expect(await local.all(), isEmpty);
      },
    );

    test('a failed later page keeps what was already cached', () async {
      stubPage([1, 2]);
      await repository.fetchPage(1, pageSize: 2);
      when(() => remote.fetchPage(limit: 2, skip: 2))
          .thenThrow(const TimeoutFailure());

      await expectLater(
        repository.fetchPage(2, pageSize: 2),
        throwsA(isA<TimeoutFailure>()),
      );

      expect(await local.all(), hasLength(2));
    });

    test('search runs on local data by name or email, any case', () async {
      await repository.createContact(ada);
      await repository.createContact(
        const ContactDetails(firstName: 'Élodie', email: 'e@example.com'),
      );

      Future<List<String>> search(String query) async => [
        for (final c in await repository.watchSearch(query).first)
          c.details.firstName,
      ];

      expect(await search('ada love'), ['Ada']);
      expect(await search('ADA@EXAMPLE'), ['Ada']);
      expect(await search('élo'), ['Élodie']);
      expect(await search('%'), isEmpty);
      verifyNever(() => remote.search(any()));
    });

    test('a superseded search is not an error', () async {
      when(() => remote.search('a')).thenThrow(const CancelledFailure());

      await expectLater(repository.searchRemote('a'), completes);
    });

    test('refreshing a contact updates the cached copy', () async {
      stubPage([1]);
      await repository.fetchPage(1, pageSize: 20);
      final id = (await local.all()).single.id;
      when(() => remote.fetchOne(1))
          .thenAnswer((_) async => serverContact(1, firstName: 'Renamed'));

      await repository.refreshContact(id);

      expect((await local.all()).single.details.firstName, 'Renamed');
    });

    test('a contact with local changes is not refreshed', () async {
      final id = await repository.createContact(ada);

      await repository.refreshContact(id);

      verifyNever(() => remote.fetchOne(any()));
    });

    test('server data never overwrites a local edit', () async {
      stubPage([1]);
      await repository.fetchPage(1, pageSize: 20);
      final id = (await local.all()).single.id;
      await repository.updateContact(id, ada);

      await repository.fetchPage(1, pageSize: 20);

      expect((await local.all()).single.details, ada);
    });

    test('server data does not bring back a deleted contact', () async {
      stubPage([1]);
      await repository.fetchPage(1, pageSize: 20);
      await repository.deleteContact((await local.all()).single.id);

      await repository.fetchPage(1, pageSize: 20);

      expect(await local.all(), isEmpty);
    });
  });

  group('offline changes', () {
    test('create is stored, listed first, pending and queued', () async {
      stubPage([1]);
      await repository.fetchPage(1, pageSize: 20);

      await repository.createContact(ada);

      final first = (await local.all()).first;
      expect(first.details, ada);
      expect(first.syncStatus, SyncStatus.pending);
      expect(await queuedTypes(), [OperationType.create]);
      expect(syncRequests, 1);
    });

    test('editing an unsent contact keeps a single create', () async {
      final id = await repository.createContact(ada);

      await repository.updateContact(
        id,
        const ContactDetails(firstName: 'Augusta'),
      );

      expect(await queuedTypes(), [OperationType.create]);
      expect((await local.all()).single.details.firstName, 'Augusta');
    });

    test('deleting an unsent contact leaves nothing to send', () async {
      final id = await repository.createContact(ada);

      await repository.deleteContact(id);

      expect(await local.all(), isEmpty);
      expect(await queuedTypes(), isEmpty);
    });

    test('edit then delete collapses into one delete', () async {
      stubPage([1]);
      await repository.fetchPage(1, pageSize: 20);
      final id = (await local.all()).single.id;

      await repository.updateContact(id, ada);
      await repository.deleteContact(id);

      expect(await local.all(), isEmpty);
      expect(await queuedTypes(), [OperationType.delete]);
    });

    test('deleting twice is harmless', () async {
      stubPage([1]);
      await repository.fetchPage(1, pageSize: 20);
      final id = (await local.all()).single.id;

      await repository.deleteContact(id);
      await repository.deleteContact(id);

      expect(await queuedTypes(), [OperationType.delete]);
    });

    test('a deleted contact cannot be edited', () async {
      final id = await repository.createContact(ada);
      await repository.deleteContact(id);

      await expectLater(
        repository.updateContact(id, ada),
        throwsA(isA<NotFoundFailure>()),
      );
    });
  });
}
