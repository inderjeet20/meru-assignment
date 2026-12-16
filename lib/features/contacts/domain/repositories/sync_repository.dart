import '../entities/sync_item.dart';

abstract interface class SyncRepository {
  Stream<List<SyncItem>> watchQueue();

  /// Sends everything that is waiting, skipping any remaining backoff delay.
  Future<void> syncNow();

  /// Gives a failed change a fresh set of attempts.
  Future<void> retry(int contactId);

  /// Drops a failed change and goes back to the server's version.
  Future<void> discard(int contactId);
}
