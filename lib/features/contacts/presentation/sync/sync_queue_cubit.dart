import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/sync_item.dart';
import '../../domain/usecases/sync_usecases.dart';

/// State is null until the queue has been read.
class SyncQueueCubit extends Cubit<List<SyncItem>?> {
  SyncQueueCubit({
    required this._watchQueue,
    required this._syncNow,
    required this._retrySync,
    required this._discardChange,
  }) : super(null);

  final WatchSyncQueue _watchQueue;
  final SyncNow _syncNow;
  final RetrySync _retrySync;
  final DiscardChange _discardChange;
  StreamSubscription<List<SyncItem>>? _subscription;

  void start() => _subscription = _watchQueue().listen(emit);

  Future<void> syncNow() => _syncNow();

  Future<void> retry(int contactId) => _retrySync(contactId);

  Future<void> discard(int contactId) => _discardChange(contactId);

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
