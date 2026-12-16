import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';
import 'contact_avatar.dart';
import 'sync_status_indicator.dart';

String displayName(Contact contact) => contact.details.fullName.isEmpty
    ? 'Unnamed contact'
    : contact.details.fullName;

class ContactTile extends StatelessWidget {
  const ContactTile({required this.contact, required this.onTap, super.key});

  final Contact contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = contact.details;
    Widget line(String text, TextStyle? style) =>
        Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);

    // Not a ListTile: this grows freely with large system font sizes.
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            ContactAvatar(contact),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  line(displayName(contact), theme.textTheme.titleMedium),
                  line(
                    details.email.isEmpty ? 'No email' : details.email,
                    theme.textTheme.bodyMedium,
                  ),
                  line(
                    details.phone.isEmpty ? 'No phone' : details.phone,
                    theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SyncStatusIndicator(contact.syncStatus),
          ],
        ),
      ),
    );
  }
}
