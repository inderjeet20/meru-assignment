import 'dart:async';
import 'dart:math';

import '../../../../core/error/failures.dart';
import '../../../../core/network/network_info.dart';
import '../../domain/entities/sync_item.dart';
import '../../domain/repositories/sync_repository.dart';
import '../local/contact_local_data_source.dart';
import '../remote/contact_remote_data_source.dart';

class RetryPolicy {
  const RetryPolicy({
    this.baseDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(minutes: 5),
    this.maxAttempts = 5,
  });

  final Duration baseDelay;
  final Duration maxDelay;
  final int maxAttempts;

  /// Doubles with each attempt: 2s, 4s, 8s, 16s with the defaults.
  Duration delayAfter(int attempts) {
    final delay = baseDelay * pow(2, max(attempts - 1, 0)).toInt();
    return delay > maxDelay ? maxDelay : delay;
  }
}

/// Sends the queue to the server, one change at a time in the order made.
class SyncEngine implements SyncRepository {
  SyncEngine({
    required this._local,
    required this._remote,
    required this._networkInfo,
    this.retryPolicy = const RetryPolicy(),
    this._now = DateTime.now,
  });

  final ContactLocalDataSource _local;
  final ContactRemoteDataSource _remote;
  final NetworkInfo _networkInfo;
  final RetryPolicy retryPolicy;
  final DateTime Function() _now;

  StreamSubscription<bool>? _connectivity;
  Timer? _retryTimer;
  Future<void>? _running;
  bool _runAgain = false;
  bool _disposed = false;

  /// Recovers interrupted work and starts listening for reconnection.
  Future<void> start() async {
    await _local.releaseClaims();
    _connectivity = _networkInfo.onStatusChange.listen((isOnline) {
      if (isOnline) unawaited(syncNow());
    });
    unawaited(syncNow());
  }

  Future<void> dispose() async {
    _disposed = true;
    _retryTimer?.cancel();
    await _connectivity?.cancel();
    await _running;
  }

  @override
  Stream<List<SyncItem>> watchQueue() => _local.watchQueue();

  @override
  Future<void> syncNow() async {
    await _local.clearBackoff();
    await flush();
  }

  @override
  Future<void> retry(int contactId) async {
    await _local.resetFailed(contactId);
    await flush();
  }

  @override
  Future<void> discard(int contactId) async {
    await _local.discard(contactId);
    final remoteId = await _local.remoteIdToRefresh(contactId);
    if (remoteId == null) return;
    try {
      await _local.cacheRemote([await _remote.fetchOne(remoteId)]);
    } on Failure {
      // Offline: the next page fetch brings the server version back.
    }
  }

  /// Sends all due changes. Only one run is active at a time; a call during a
  /// run makes it go round once more.
  Future<void> flush() {
    if (_disposed) return Future.value();
    final running = _running;
    if (running != null) {
      _runAgain = true;
      return running;
    }
    return _running = _drain();
  }

  Future<void> _drain() async {
    try {
      do {
        _runAgain = false;
        _retryTimer?.cancel();
        if (!await _networkInfo.isOnline) continue;

        for (final contactId in await _local.dueContactIds(_now())) {
          final change = await _local.claim(contactId);
          if (change == null) continue;
          // Stop on a lost connection; the rest would fail the same way.
          if (!await _send(change)) break;
        }
        await _scheduleRetry();
      } while (_runAgain && !_disposed);
    } finally {
      // Cleared here, not in a later callback, so no call can slip between
      // the last check of _runAgain and the end of the run.
      _running = null;
    }
  }

  /// Returns false if the connection dropped.
  Future<bool> _send(PendingChange change) async {
    try {
      switch (change.type) {
        case OperationType.create:
          final remoteId = await _remote.create(change.details);
          await _local.complete(change, newRemoteId: remoteId);
        case OperationType.update:
          await _remote.update(change.remoteId!, change.details);
          await _local.complete(change);
        case OperationType.delete:
          // Null when a create was still running at delete time and then the
          // app stopped: there is no server record to remove.
          final remoteId = change.remoteId;
          if (remoteId != null) await _remote.delete(remoteId);
          await _local.complete(change);
      }
    } on NotFoundFailure catch (failure) {
      // Already gone is a successful delete. DummyJSON also never stores
      // created users, so updating one of ours always reports "not found".
      final isExpected =
          change.type == OperationType.delete || change.createdLocally;
      if (isExpected) {
        await _local.complete(change);
      } else {
        await _fail(change, failure, permanent: true);
      }
    } on RejectedFailure catch (failure) {
      await _fail(change, failure, permanent: true);
    } on NetworkFailure catch (failure) {
      await _postpone(change, failure);
      return false;
    } on Failure catch (failure) {
      await _fail(change, failure);
    }
    return true;
  }

  /// Being disconnected says nothing about the change itself, so it does not
  /// use up one of its attempts.
  Future<void> _postpone(PendingChange change, Failure failure) {
    return _local.recordFailure(
      change,
      error: failure.message,
      attempts: change.attempts,
      hasFailed: false,
      nextAttemptAt: _now().add(retryPolicy.delayAfter(change.attempts + 1)),
    );
  }

  Future<void> _fail(
    PendingChange change,
    Failure failure, {
    bool permanent = false,
  }) {
    final attempts = change.attempts + 1;
    final giveUp = permanent || attempts >= retryPolicy.maxAttempts;
    return _local.recordFailure(
      change,
      error: failure.message,
      attempts: attempts,
      hasFailed: giveUp,
      nextAttemptAt: giveUp
          ? null
          : _now().add(retryPolicy.delayAfter(attempts)),
    );
  }

  Future<void> _scheduleRetry() async {
    final retryAt = await _local.earliestRetryAt();
    if (retryAt == null || _disposed) return;
    final wait = retryAt.difference(_now());
    // The database stores whole seconds, so never spin on a zero wait.
    _retryTimer = Timer(
      wait > Duration.zero ? wait : const Duration(seconds: 1),
      () => unawaited(flush()),
    );
  }
}
