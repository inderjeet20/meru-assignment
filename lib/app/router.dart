import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/routing/routes.dart';
import '../features/contacts/presentation/detail/contact_detail_cubit.dart';
import '../features/contacts/presentation/detail/contact_detail_page.dart';
import '../features/contacts/presentation/form/contact_form_cubit.dart';
import '../features/contacts/presentation/form/contact_form_page.dart';
import '../features/contacts/presentation/list/contact_list_cubit.dart';
import '../features/contacts/presentation/list/contact_list_page.dart';
import '../features/contacts/presentation/sync/sync_queue_cubit.dart';
import '../features/contacts/presentation/sync/sync_queue_page.dart';

/// Maps routes to screens and hands each screen its cubit.
GoRouter createRouter(GetIt di) {
  Widget form(int? contactId) => BlocProvider(
    create: (_) {
      final cubit = ContactFormCubit(
        contactId: contactId,
        watchContact: di(),
        saveContact: di(),
      );
      unawaited(cubit.load());
      return cubit;
    },
    child: const ContactFormPage(),
  );

  // Ids are database keys starting at 1, so 0 reads as "not found".
  int idFrom(GoRouterState state) =>
      int.tryParse(state.pathParameters['id']!) ?? 0;

  return GoRouter(
    routes: [
      GoRoute(
        path: Routes.contacts,
        builder: (_, _) => BlocProvider(
          create: (_) {
            final cubit = ContactListCubit(
              watchContacts: di(),
              fetchPage: di(),
              searchContacts: di(),
              deleteContact: di(),
              watchQueue: di(),
              syncNow: di(),
              networkInfo: di(),
            );
            unawaited(cubit.start());
            return cubit;
          },
          child: const ContactListPage(),
        ),
      ),
      // Listed before the pattern below so "new" is not read as an id.
      GoRoute(path: Routes.newContact, builder: (_, _) => form(null)),
      GoRoute(
        path: Routes.contactPattern,
        builder: (_, state) => BlocProvider(
          create: (_) => ContactDetailCubit(
            contactId: idFrom(state),
            watchContact: di(),
            refreshContact: di(),
            deleteContact: di(),
          )..start(),
          child: const ContactDetailPage(),
        ),
      ),
      GoRoute(
        path: Routes.editPattern,
        builder: (_, state) => form(idFrom(state)),
      ),
      GoRoute(
        path: Routes.syncQueue,
        builder: (_, _) => BlocProvider(
          create: (_) => SyncQueueCubit(
            watchQueue: di(),
            syncNow: di(),
            retrySync: di(),
            discardChange: di(),
          )..start(),
          child: const SyncQueuePage(),
        ),
      ),
    ],
  );
}
