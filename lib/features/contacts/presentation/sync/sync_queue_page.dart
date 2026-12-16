import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/sync_item.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/status_view.dart';
import 'sync_queue_cubit.dart';

class SyncQueuePage extends StatelessWidget {
  const SyncQueuePage({super.key});

  @override
  Widget build(BuildContext context) {
    final items = context.watch<SyncQueueCubit>().state;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync queue'),
        actions: [
          IconButton(
            tooltip: 'Sync now',
            icon: const Icon(Icons.sync),
            onPressed: context.read<SyncQueueCubit>().syncNow,
          ),
        ],
      ),
      body: switch (items) {
        null => const Center(child: CircularProgressIndicator()),
        [] => const Center(
          child: SingleChildScrollView(
            child: StatusView(
              icon: Icons.cloud_done_outlined,
              title: 'All changes synced',
              message: 'Changes waiting to be sent will appear here.',
            ),
          ),
        ),
        _ => SafeArea(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) => _QueueRow(items[index]),
          ),
        ),
      },
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow(this.item);

  final SyncItem item;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SyncQueueCubit>();
    final action = switch (item.type) {
      OperationType.create => 'Create',
      OperationType.update => 'Update',
      OperationType.delete => 'Delete',
    };
    final error = item.lastError;
    final status = item.hasFailed
        ? 'Failed: $error'
        : error != null
        ? 'Will retry. Attempts: ${item.attempts}. $error'
        : 'Waiting to sync';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$action · ${item.contactName}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            status,
            style: item.hasFailed
                ? TextStyle(color: Theme.of(context).colorScheme.error)
                : null,
          ),
          if (item.hasFailed)
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => cubit.retry(item.contactId),
                  child: const Text('Retry'),
                ),
                TextButton(
                  onPressed: () => _discard(context),
                  child: const Text('Discard change'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _discard(BuildContext context) async {
    final cubit = context.read<SyncQueueCubit>();
    final confirmed = await confirm(
      context,
      title: 'Discard change?',
      message: item.type == OperationType.create
          ? 'This contact was never saved to the server and will be removed.'
          : 'The server version of this contact will be restored.',
      confirmLabel: 'Discard',
    );
    if (confirmed) await cubit.discard(item.contactId);
  }
}
