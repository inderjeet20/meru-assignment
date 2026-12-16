import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_repositories.dart';
import '../helpers/pump_app.dart';

void main() {
  late FakeContactRepository repository;

  setUp(() => repository = FakeContactRepository());

  Future<void> openForm(WidgetTester tester) async {
    await pumpApp(tester, repository);
    await tester.tap(find.byTooltip('Add contact'));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String label, String text) =>
      tester.enterText(find.widgetWithText(TextFormField, label), text);

  Future<void> tapSave(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pump();
  }

  testWidgets('invalid input shows inline messages and is not saved', (
    tester,
  ) async {
    await openForm(tester);
    await fill(tester, 'Email *', 'not-an-email');
    await fill(tester, 'Phone *', '123');

    await tapSave(tester);

    expect(find.text('First name is required'), findsOneWidget);
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(
      find.text('Enter a valid phone number (7 to 15 digits)'),
      findsOneWidget,
    );
    expect(repository.created, isEmpty);
  });

  testWidgets('tapping Save twice creates one contact', (tester) async {
    final writing = Completer<void>();
    repository.onCreate = () => writing.future;
    await openForm(tester);
    await fill(tester, 'First name *', 'Ada');
    await fill(tester, 'Email *', 'ada@example.com');
    await fill(tester, 'Phone *', '+44 20 7946 0958');

    await tapSave(tester);
    await tester.tap(find.text('Save'), warnIfMissed: false);
    await tester.pump();
    writing.complete();
    await tester.pumpAndSettle();

    expect(repository.created, hasLength(1));
    // Back on the list, with the new row.
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Contact saved'), findsOneWidget);
  });
}
