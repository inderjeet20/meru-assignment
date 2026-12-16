import 'dart:async';

import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/features/contacts/data/local/app_database.dart';
import 'package:contacts_manager/features/contacts/data/local/contact_local_data_source.dart';
import 'package:contacts_manager/features/contacts/data/sync/sync_engine.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/fakes.dart';

void main() {
  late AppDatabase database;
  late ContactLocalDataSource local;
  late MockRemote remote;
  late FakeNetworkInfo network;
  late SyncEngine engine;
  late DateTime now;

  setUpAll(() => registerFallbackValue(const ContactDetails()));

  setUp(() {
    database = inMemoryDatabase();
    local = ContactLocalDataSource(database);
    remote = MockRemote();
    network = FakeNetworkInfo();
    now = DateTime(2026, 1, 1, 12);
    engine = SyncEngine(
      local: local,
      remote: remote,
      networkInfo: network,
      retryPolicy: const RetryPolicy(maxAttempts: 3),
      now: () => now,
    );
    when(() => remote.create(any())).thenAnswer((_) async => 209);
    when(() => remote.update(any(), any())).thenAnswer((_) async {});
    when(() => remote.delete(any())).thenAnswer((_) async {});
  });

  tearDown(() async {
    await engine.dispose();
    await database.close();
  });

  Future<List<SyncItem>> queue() => local.watchQueue().first;

  /// A contact that came from the server, so it has a server id.
  Future<int> serverRecord() async {
    await local.cacheRemote([serverContact(7)]);
    return (await local.all()).single.id;
  }

  group('flushing', () {
    test('sends nothing while offline', () async {
      network.online = false;
      await local.insertLocal(ada);

      await engine.flush();

      verifyNever(() => remote.create(any()));
      expect(await queue(), hasLength(1));
    });

    test('sends changes in order and marks them synced', () async {
      final id = await serverRecord();
      await local.insertLocal(ada);
      await local.deleteLocal(id);

      await engine.flush();

      verifyInOrder([() => remote.create(ada), () => remote.delete(7)]);
      expect(await queue(), isEmpty);
      expect((await local.all()).single.syncStatus, SyncStatus.synced);
    });

    test('runs automatically when the connection returns', () async {
      network.online = false;
      await engine.start();
      await local.insertLocal(ada);

      network.setOnline(true);
      await pumpAsync();

      verify(() => remote.create(ada)).called(1);
      expect(await queue(), isEmpty);
    });

    test('overlapping calls send a change only once', () async {
      await local.insertLocal(ada);

      await Future.wait([engine.flush(), engine.flush()]);

      verify(() => remote.create(any())).called(1);
    });
  });

  group('failures', () {
    test('retries with exponential backoff, then gives up', () async {
      when(() => remote.create(any())).thenThrow(const ServerFailure(500));
      await local.insertLocal(ada);

      await engine.flush();
      expect((await queue()).single.nextAttemptAt, after(now, seconds: 2));

      // Not due yet.
      await engine.flush();
      verify(() => remote.create(any())).called(1);

      now = now.add(const Duration(seconds: 2));
      await engine.flush();
      expect((await queue()).single.nextAttemptAt, after(now, seconds: 4));

      now = now.add(const Duration(seconds: 4));
      await engine.flush();

      final item = (await queue()).single;
      expect(item.hasFailed, isTrue);
      expect(item.attempts, 3);
      expect(item.lastError, contains('500'));
      expect((await local.all()).single.syncStatus, SyncStatus.failed);
    });

    test('a rejected change fails at once and can be retried', () async {
      when(() => remote.create(any())).thenThrow(const RejectedFailure(400));
      final id = await local.insertLocal(ada);

      await engine.flush();
      expect((await queue()).single.hasFailed, isTrue);

      when(() => remote.create(any())).thenAnswer((_) async => 209);
      await engine.retry(id);

      expect(await queue(), isEmpty);
    });

    test('discarding a failed edit goes back to the server version', () async {
      when(() => remote.update(any(), any()))
          .thenThrow(const RejectedFailure(400));
      when(() => remote.fetchOne(7)).thenAnswer((_) async => serverContact(7));
      final id = await serverRecord();
      await local.updateLocal(id, ada);
      await engine.flush();

      await engine.discard(id);

      expect((await local.all()).single.details, serverContact(7).details);
    });

    test('discarding a failed delete restores the contact', () async {
      when(() => remote.delete(any())).thenThrow(const RejectedFailure(403));
      when(() => remote.fetchOne(7)).thenThrow(const NetworkFailure());
      final id = await serverRecord();
      await local.deleteLocal(id);
      await engine.flush();

      await engine.discard(id);

      expect(await queue(), isEmpty);
      expect((await local.all()).single.id, id);
    });

    test('losing the connection mid-sync stops without using tries', () async {
      when(() => remote.create(any())).thenThrow(const NetworkFailure());
      await local.insertLocal(ada);
      await local.insertLocal(ada);

      await engine.flush();

      verify(() => remote.create(any())).called(1);
      final items = await queue();
      expect(items.map((i) => i.attempts), [0, 0]);
      expect(items.map((i) => i.hasFailed), [false, false]);
    });

    test('a server error does not hold up other contacts', () async {
      final id = await serverRecord();
      await local.updateLocal(id, ada);
      await local.insertLocal(ada);
      when(() => remote.update(any(), any()))
          .thenThrow(const ServerFailure(503));

      await engine.flush();

      verify(() => remote.create(any())).called(1);
      expect((await queue()).single.type, OperationType.update);
    });

    test('a scheduled retry runs by itself', () async {
      final timed = SyncEngine(
        local: local,
        remote: remote,
        networkInfo: network,
        retryPolicy: const RetryPolicy(baseDelay: Duration(seconds: 1)),
      );
      addTearDown(timed.dispose);
      var calls = 0;
      when(() => remote.create(any())).thenAnswer((_) async {
        if (calls++ == 0) throw const ServerFailure(500);
        return 209;
      });
      await local.insertLocal(ada);

      await timed.flush();
      await Future<void>.delayed(const Duration(milliseconds: 2500));

      expect(calls, 2);
      expect(await queue(), isEmpty);
    });
  });

  group('missing records', () {
    test('deleting an already deleted record counts as success', () async {
      when(() => remote.delete(any())).thenThrow(const NotFoundFailure());
      await local.deleteLocal(await serverRecord());

      await engine.flush();

      expect(await queue(), isEmpty);
    });

    test('updating a contact the server never kept succeeds', () async {
      when(() => remote.update(any(), any()))
          .thenThrow(const NotFoundFailure());
      final id = await local.insertLocal(ada);
      await engine.flush();

      await local.updateLocal(id, ada);
      await engine.flush();

      expect(await queue(), isEmpty);
    });

    test('updating a server record that is gone is reported', () async {
      when(() => remote.update(any(), any()))
          .thenThrow(const NotFoundFailure());
      await local.updateLocal(await serverRecord(), ada);

      await engine.flush();

      expect((await queue()).single.hasFailed, isTrue);
    });
  });

  group('changes made while a request is running', () {
    late Completer<int> response;
    late Future<void> flushing;
    late int id;

    setUp(() async {
      response = Completer<int>();
      when(() => remote.create(any())).thenAnswer((_) => response.future);
      id = await local.insertLocal(ada);
      flushing = engine.flush();
      await pumpAsync();
    });

    test('an edit is sent afterwards as an update', () async {
      const edited = ContactDetails(firstName: 'Augusta');
      await local.updateLocal(id, edited);
      unawaited(engine.flush());

      response.complete(209);
      await flushing;

      verify(() => remote.create(ada)).called(1);
      verify(() => remote.update(209, edited)).called(1);
      expect(await queue(), isEmpty);
    });

    test('a delete is sent after the create finishes', () async {
      await local.deleteLocal(id);
      unawaited(engine.flush());

      response.complete(209);
      await flushing;

      verify(() => remote.delete(209)).called(1);
      expect(await queue(), isEmpty);
      expect(await local.all(), isEmpty);
    });

    test('a delete needs no request if the create fails', () async {
      await local.deleteLocal(id);

      response.completeError(const ServerFailure(500));
      await flushing;

      verifyNever(() => remote.delete(any()));
      expect(await queue(), isEmpty);
    });
  });

  test('backoff doubles and is capped', () {
    const policy = RetryPolicy(maxDelay: Duration(seconds: 10));

    expect(
      [for (var i = 1; i <= 5; i++) policy.delayAfter(i).inSeconds],
      [2, 4, 8, 10, 10],
    );
  });
}

Matcher after(DateTime time, {required int seconds}) =>
    equals(time.add(Duration(seconds: seconds)));
