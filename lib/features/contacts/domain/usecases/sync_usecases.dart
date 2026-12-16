import '../entities/sync_item.dart';
import '../repositories/sync_repository.dart';

class WatchSyncQueue {
  const WatchSyncQueue(this._repository);
  final SyncRepository _repository;

  Stream<List<SyncItem>> call() => _repository.watchQueue();
}

class SyncNow {
  const SyncNow(this._repository);
  final SyncRepository _repository;

  Future<void> call() => _repository.syncNow();
}

class RetrySync {
  const RetrySync(this._repository);
  final SyncRepository _repository;

  Future<void> call(int contactId) => _repository.retry(contactId);
}

class DiscardChange {
  const DiscardChange(this._repository);
  final SyncRepository _repository;

  Future<void> call(int contactId) => _repository.discard(contactId);
}
