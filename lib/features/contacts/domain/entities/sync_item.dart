import 'package:equatable/equatable.dart';

enum OperationType { create, update, delete }

/// One queued change, as shown to the user.
class SyncItem extends Equatable {
  const SyncItem({
    required this.contactId,
    required this.contactName,
    required this.type,
    required this.attempts,
    required this.hasFailed,
    this.lastError,
    this.nextAttemptAt,
  });

  final int contactId;
  final String contactName;
  final OperationType type;
  final int attempts;

  /// True once automatic retries have stopped and the user has to act.
  final bool hasFailed;
  final String? lastError;
  final DateTime? nextAttemptAt;

  @override
  List<Object?> get props => [
    contactId,
    contactName,
    type,
    attempts,
    hasFailed,
    lastError,
    nextAttemptAt,
  ];
}
