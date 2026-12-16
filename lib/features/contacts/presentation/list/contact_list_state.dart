import 'package:equatable/equatable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/contact.dart';

enum ListPhase { loading, ready, empty, error }

class ContactListState extends Equatable {
  const ContactListState({
    this.contacts,
    this.query = '',
    this.isOffline = false,
    this.isFetching = false,
    this.isSearching = false,
    this.isLoadingMore = false,
    this.hasMoreLocal = false,
    this.hasMoreRemote = true,
    this.failure,
    this.loadMoreFailure,
    this.queuedChanges = 0,
    this.failedChanges = 0,
  });

  /// Null until local storage has answered for the first time.
  final List<Contact>? contacts;
  final String query;
  final bool isOffline;

  /// The first page is being requested.
  final bool isFetching;
  final bool isSearching;
  final bool isLoadingMore;
  final bool hasMoreLocal;
  final bool hasMoreRemote;

  /// Why the last first-page request failed.
  final Failure? failure;
  final Failure? loadMoreFailure;
  final int queuedChanges;
  final int failedChanges;

  bool get hasMore => query.isEmpty && (hasMoreLocal || hasMoreRemote);

  /// Cached contacts are always shown, whatever the network is doing.
  ListPhase get phase {
    final current = contacts;
    if (current == null) return ListPhase.loading;
    if (current.isNotEmpty) return ListPhase.ready;
    if (query.isNotEmpty) {
      return isSearching ? ListPhase.loading : ListPhase.empty;
    }
    if (isFetching) return ListPhase.loading;
    return failure == null ? ListPhase.empty : ListPhase.error;
  }

  /// The failures are passed as functions so they can be set back to null.
  ContactListState copyWith({
    List<Contact>? contacts,
    String? query,
    bool? isOffline,
    bool? isFetching,
    bool? isSearching,
    bool? isLoadingMore,
    bool? hasMoreLocal,
    bool? hasMoreRemote,
    Failure? Function()? failure,
    Failure? Function()? loadMoreFailure,
    int? queuedChanges,
    int? failedChanges,
  }) => ContactListState(
    contacts: contacts ?? this.contacts,
    query: query ?? this.query,
    isOffline: isOffline ?? this.isOffline,
    isFetching: isFetching ?? this.isFetching,
    isSearching: isSearching ?? this.isSearching,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMoreLocal: hasMoreLocal ?? this.hasMoreLocal,
    hasMoreRemote: hasMoreRemote ?? this.hasMoreRemote,
    failure: failure == null ? this.failure : failure(),
    loadMoreFailure: loadMoreFailure == null
        ? this.loadMoreFailure
        : loadMoreFailure(),
    queuedChanges: queuedChanges ?? this.queuedChanges,
    failedChanges: failedChanges ?? this.failedChanges,
  );

  @override
  List<Object?> get props => [
    contacts,
    query,
    isOffline,
    isFetching,
    isSearching,
    isLoadingMore,
    hasMoreLocal,
    hasMoreRemote,
    failure,
    loadMoreFailure,
    queuedChanges,
    failedChanges,
  ];
}
