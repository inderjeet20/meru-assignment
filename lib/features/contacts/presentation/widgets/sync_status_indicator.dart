import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';

extension SyncStatusPresentation on SyncStatus {
  String get label => switch (this) {
    SyncStatus.synced => 'Synced',
    SyncStatus.pending => 'Pending sync',
    SyncStatus.failed => 'Sync failed',
  };

  IconData get icon => switch (this) {
    SyncStatus.synced => Icons.cloud_done_outlined,
    SyncStatus.pending => Icons.cloud_upload_outlined,
    SyncStatus.failed => Icons.error_outline,
  };

  Color color(ColorScheme colors) => switch (this) {
    SyncStatus.synced => colors.outline,
    SyncStatus.pending => colors.tertiary,
    SyncStatus.failed => colors.error,
  };
}

class SyncStatusIndicator extends StatelessWidget {
  const SyncStatusIndicator(this.status, {super.key});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: status.label,
    child: Icon(
      status.icon,
      size: 20,
      color: status.color(Theme.of(context).colorScheme),
    ),
  );
}
