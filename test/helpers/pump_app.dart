import 'package:contacts_manager/app/app.dart';
import 'package:contacts_manager/app/di.dart';
import 'package:contacts_manager/app/router.dart';
import 'package:contacts_manager/core/network/network_info.dart';
import 'package:contacts_manager/core/theme/theme_cubit.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contact_repository.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/sync_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repositories.dart';
import 'fakes.dart';

/// Boots the real router and screens on top of fake data.
Future<void> pumpApp(
  WidgetTester tester,
  FakeContactRepository repository, {
  FakeNetworkInfo? network,
  bool settle = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  final di = GetIt.asNewInstance()
    ..registerSingleton<NetworkInfo>(network ?? FakeNetworkInfo())
    ..registerSingleton<ContactRepository>(repository)
    ..registerSingleton<SyncRepository>(FakeSyncRepository());
  registerUseCases(di);

  await tester.pumpWidget(
    ContactsApp(
      router: createRouter(di),
      themeCubit: ThemeCubit(await SharedPreferences.getInstance()),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}
