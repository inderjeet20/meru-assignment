import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/network_info.dart';
import '../core/theme/theme_cubit.dart';
import '../features/contacts/data/local/app_database.dart';
import '../features/contacts/data/local/contact_local_data_source.dart';
import '../features/contacts/data/remote/contact_remote_data_source.dart';
import '../features/contacts/data/repositories/contact_repository_impl.dart';
import '../features/contacts/data/sync/sync_engine.dart';
import '../features/contacts/domain/repositories/contact_repository.dart';
import '../features/contacts/domain/repositories/sync_repository.dart';
import '../features/contacts/domain/usecases/contact_usecases.dart';
import '../features/contacts/domain/usecases/sync_usecases.dart';

/// The only place that knows which implementation backs each interface.
/// The container is read here and in the router, never from widgets.
Future<GetIt> buildContainer() async {
  final di = GetIt.asNewInstance();
  final preferences = await SharedPreferences.getInstance();

  di
    ..registerSingleton(ThemeCubit(preferences))
    ..registerLazySingleton<NetworkInfo>(
      () => ConnectivityNetworkInfo(Connectivity()),
    )
    ..registerLazySingleton(() => AppDatabase(driftDatabase(name: 'contacts')))
    ..registerLazySingleton(() => ContactLocalDataSource(di()))
    ..registerLazySingleton<ContactRemoteDataSource>(
      () => DioContactRemoteDataSource(
        Dio(DioContactRemoteDataSource.defaultOptions),
      ),
    )
    ..registerLazySingleton(
      () => SyncEngine(local: di(), remote: di(), networkInfo: di()),
    )
    ..registerLazySingleton<SyncRepository>(() => di<SyncEngine>())
    ..registerLazySingleton<ContactRepository>(
      () => ContactRepositoryImpl(
        local: di(),
        remote: di(),
        onLocalChange: di<SyncEngine>().flush,
      ),
    );
  registerUseCases(di);
  return di;
}

/// Use cases need only the two repository interfaces, so tests can register
/// fakes and reuse this.
void registerUseCases(GetIt di) {
  di
    ..registerFactory(() => WatchContacts(di()))
    ..registerFactory(() => FetchContactsPage(di()))
    ..registerFactory(() => SearchContacts(di()))
    ..registerFactory(() => WatchContact(di()))
    ..registerFactory(() => RefreshContact(di()))
    ..registerFactory(() => SaveContact(di()))
    ..registerFactory(() => DeleteContact(di()))
    ..registerFactory(() => WatchSyncQueue(di()))
    ..registerFactory(() => SyncNow(di()))
    ..registerFactory(() => RetrySync(di()))
    ..registerFactory(() => DiscardChange(di()));
}
