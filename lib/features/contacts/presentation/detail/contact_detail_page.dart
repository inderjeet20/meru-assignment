import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/routing/routes.dart';
import '../../domain/entities/contact.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/contact_avatar.dart';
import '../widgets/contact_tile.dart';
import '../widgets/status_view.dart';
import '../widgets/sync_status_indicator.dart';
import 'contact_detail_cubit.dart';

class ContactDetailPage extends StatelessWidget {
  const ContactDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ContactDetailCubit, ContactDetailState>(
      // Leave the screen when the contact on it gets deleted.
      listenWhen: (previous, current) =>
          previous.contact != null && current.contact == null,
      listener: (context, _) => context.pop(),
      builder: (context, state) {
        final contact = state.contact;
        return Scaffold(
          appBar: AppBar(
            actions: [
              if (contact != null) ...[
                IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => context.push(Routes.edit(contact.id)),
                ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(context, contact),
                ),
              ],
            ],
          ),
          body: state.isLoading
              ? const Center(child: CircularProgressIndicator())
              : contact == null
              ? const SingleChildScrollView(
                  child: StatusView(
                    icon: Icons.person_off_outlined,
                    title: 'Contact not found',
                    message: 'It may have been deleted.',
                  ),
                )
              : _Details(contact),
        );
      },
    );
  }

  Future<void> _delete(BuildContext context, Contact contact) async {
    final cubit = context.read<ContactDetailCubit>();
    if (await confirmDelete(context, displayName(contact))) {
      await cubit.delete();
    }
  }
}

class _Details extends StatelessWidget {
  const _Details(this.contact);

  final Contact contact;

  @override
  Widget build(BuildContext context) {
    final details = contact.details;
    final fields = [
      (Icons.email_outlined, 'Email', details.email),
      (Icons.phone_outlined, 'Phone', details.phone),
      (Icons.business_outlined, 'Company', details.company),
      (Icons.badge_outlined, 'Job title', details.jobTitle),
      (Icons.home_outlined, 'Address', details.address),
      (Icons.location_city_outlined, 'City', details.city),
      (Icons.cake_outlined, 'Birth date', contact.birthDate),
    ];

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        Center(child: ContactAvatar(contact, radius: 48)),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            displayName(contact),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Chip(
            avatar: SyncStatusIndicator(contact.syncStatus),
            label: Text(contact.syncStatus.label),
          ),
        ),
        const SizedBox(height: 8),
        for (final (icon, label, value) in fields)
          ListTile(
            leading: Icon(icon),
            title: SelectableText(value.isEmpty ? 'Not provided' : value),
            subtitle: Text(label),
          ),
      ],
    );
  }
}
