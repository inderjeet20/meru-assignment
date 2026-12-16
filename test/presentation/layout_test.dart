import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_repositories.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// Flutter reports overflow as an exception, which fails the test by itself.
void main() {
  final longContact = Contact(
    id: 1,
    details: ContactDetails(
      firstName: 'Wolfeschlegelsteinhausenbergerdorff' * 3,
      lastName: '👩🏽‍💻 Ñandú — مرحبا 李小龍',
      email: '${'very.long.address' * 6}@example.com',
      phone: '+1 (555) 000-0000 ' * 4,
      company: 'A very long company name ' * 8,
    ),
    syncStatus: SyncStatus.failed,
  );

  for (final (name, size) in [
    ('small phone', const Size(320, 480)),
    ('landscape', const Size(640, 320)),
  ]) {
    testWidgets('long text at triple size does not overflow: $name', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repository = FakeContactRepository()..add(longContact);

      // List, with the offline banner taking extra height.
      await pumpApp(
        tester,
        repository,
        network: FakeNetworkInfo(online: false),
      );

      // Detail. The row may start below the fold at this size.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Wolfe').first);
      await tester.pumpAndSettle();

      // Delete dialog.
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Form, with validation errors showing.
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('the theme choice is applied', (tester) async {
    await pumpApp(tester, FakeContactRepository());
    ThemeMode? mode() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode;
    expect(mode(), ThemeMode.system);

    await tester.tap(find.byTooltip('Theme: system'));
    await tester.pumpAndSettle();

    expect(mode(), ThemeMode.light);
  });
}
