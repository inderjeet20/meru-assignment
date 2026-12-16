import 'dart:async';

import 'package:contacts_manager/core/error/failures.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_repositories.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

void main() {
  late FakeContactRepository repository;

  setUp(() => repository = FakeContactRepository());

  testWidgets('shows a spinner until the first page arrives', (tester) async {
    final response = Completer<bool>();
    repository.onFetchPage = (_) => response.future;

    await pumpApp(tester, repository, settle: false);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    response.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('No contacts yet'), findsOneWidget);
  });

  testWidgets('rows show details, sync status and fallbacks', (tester) async {
    repository
      ..add(contact(1))
      ..add(
        const Contact(
          id: 2,
          details: ContactDetails(firstName: 'Bare'),
          syncStatus: SyncStatus.pending,
        ),
      );

    await pumpApp(tester, repository);

    expect(find.text('Person 1'), findsOneWidget);
    expect(find.text('p1@example.com'), findsOneWidget);
    expect(find.text('No email'), findsOneWidget);
    expect(find.text('No phone'), findsOneWidget);
    expect(find.byTooltip('Synced'), findsOneWidget);
    expect(find.byTooltip('Pending sync'), findsOneWidget);
  });

  testWidgets('first run offline explains itself and recovers', (tester) async {
    final network = FakeNetworkInfo(online: false);
    repository.onFetchPage = (_) async => throw const NetworkFailure();

    await pumpApp(tester, repository, network: network);

    expect(find.text("You're offline"), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    repository.onFetchPage = (_) async {
      repository.add(contact(1));
      return false;
    };
    network.setOnline(true);
    await tester.pumpAndSettle();

    expect(find.text('Person 1'), findsOneWidget);
  });

  testWidgets('a server error offers a retry', (tester) async {
    repository.onFetchPage = (_) async => throw const ServerFailure(500);
    await pumpApp(tester, repository);
    expect(find.text("Couldn't load contacts"), findsOneWidget);

    repository.onFetchPage = (_) async => false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('No contacts yet'), findsOneWidget);
  });

  testWidgets('typing sends one search, after the debounce', (tester) async {
    await pumpApp(tester, repository..add(contact(1)));

    for (final text in ['P', 'Pe', 'Per', 'Zed']) {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(repository.remoteSearches, isEmpty);

    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(repository.remoteSearches, ['Zed']);
    expect(find.text('No matches'), findsOneWidget);
  });

  testWidgets('a slow earlier search cannot replace newer results', (
    tester,
  ) async {
    final slow = Completer<void>();
    repository
      ..add(contact(1, firstName: 'Alpha'))
      ..add(contact(2, firstName: 'Beta'))
      ..onSearch = (query) async {
        if (query == 'Alpha') await slow.future;
      };
    await pumpApp(tester, repository);

    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(const Duration(milliseconds: 400));
    }

    await type('Alpha');
    await type('Beta');
    slow.complete();
    await tester.pumpAndSettle();

    expect(find.text('Beta 2'), findsOneWidget);
    expect(find.text('Alpha 1'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('scrolling down loads the next page', (tester) async {
    for (var i = 1; i <= 20; i++) {
      repository.add(contact(i));
    }
    repository.onFetchPage = (page) async => page == 1;
    await pumpApp(tester, repository);
    expect(repository.requestedPages, [1]);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    expect(repository.requestedPages, [1, 2]);
  });

  testWidgets('a failed next page shows a retry footer', (tester) async {
    for (var i = 1; i <= 20; i++) {
      repository.add(contact(i));
    }
    repository.onFetchPage = (page) async {
      if (page > 1) throw const TimeoutFailure();
      return true;
    };
    await pumpApp(tester, repository);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    expect(find.textContaining("Couldn't load more"), findsOneWidget);
    // It waits for the user; scrolling does not hammer the server.
    expect(repository.requestedPages, [1, 2]);
  });

  testWidgets('swipe delete asks first, then removes the row', (tester) async {
    await pumpApp(tester, repository..add(contact(1)));

    await tester.drag(find.text('Person 1'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Person 1'), findsOneWidget);

    await tester.drag(find.text('Person 1'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Person 1'), findsNothing);
    expect(repository.contacts, isEmpty);
  });
}
