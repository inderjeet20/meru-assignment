import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/di.dart';
import 'app/router.dart';
import 'features/contacts/data/sync/sync_engine.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final di = await buildContainer();
  await di<SyncEngine>().start();
  runApp(ContactsApp(router: createRouter(di), themeCubit: di()));
}
