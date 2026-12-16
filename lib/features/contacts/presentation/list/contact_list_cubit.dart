import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/network_info.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_item.dart';
import '../../domain/usecases/contact_usecases.dart';
import '../../domain/usecases/sync_usecases.dart';
import 'contact_list_state.dart';

/// Drives the list. Rows always come from local storage: scrolling widens the
/// window read from it, and network requests only fill it.
class ContactListCubit extends Cubit<ContactListState> {
  ContactListCubit({
    required this._watchContacts,
    required this._fetchPage,
    required this._searchContacts,
    required this._deleteContact,
    required this._watchQueue,
    required this._syncNow,
    required this._networkInfo,
    this.pageSize = 20,
    this.searchDebounce = const Duration(milliseconds: 350),
  }) : super(const ContactListState());

  final WatchContacts _watchContacts;
  final FetchContactsPage _fetchPage;
  final SearchContacts _searchContacts;
  final DeleteContact _deleteContact;
  final WatchSyncQueue _watchQueue;
  final SyncNow _syncNow;
  final NetworkInfo _networkInfo;
  final int pageSize;
  final Duration searchDebounce;

  StreamSubscription<List<Contact>>? _contacts;
  StreamSubscription<List<SyncItem>>? _queue;
  StreamSubscription<bool>? _connectivity;
  Timer? _debounce;
  int _pages = 1;

  /// Results of superseded requests are recognised by these and ignored.
  int _listGeneration = 0;
  int _searchGeneration = 0;

  Future<void> start() async {
    _connectivity = _networkInfo.onStatusChange.listen(_onConnectivity);
    _queue = _watchQueue().listen(
      (items) => emit(
        state.copyWith(
          queuedChanges: items.length,
          failedChanges: items.where((item) => item.hasFailed).length,
        ),
      ),
    );
    _watch();
    final isOnline = await _networkInfo.isOnline;
    if (isClosed) return;
    emit(state.copyWith(isOffline: !isOnline));
    await _fetchFirstPage();
  }

  /// Pull-to-refresh: sends queued changes and re-reads page one. Returns the
  /// failure, if any, so the screen can report it.
  Future<Failure?> refresh() async {
    unawaited(_syncNow());
    await _fetchFirstPage();
    return isClosed ? null : state.failure;
  }

  Future<void> loadMore() async {
    final canLoad =
        state.contacts != null &&
        state.hasMore &&
        !state.isFetching &&
        !state.isLoadingMore &&
        state.loadMoreFailure == null;
    if (!canLoad) return;

    final generation = _listGeneration;
    final page = _pages + 1;
    emit(state.copyWith(isLoadingMore: true));
    try {
      final hasMore = await _fetchPage(page, pageSize: pageSize);
      if (isClosed || generation != _listGeneration) return;
      _pages = page;
      emit(state.copyWith(isLoadingMore: false, hasMoreRemote: hasMore));
      _watch();
    } on Failure catch (failure) {
      if (isClosed || generation != _listGeneration) return;
      // Without a connection, keep scrolling through what is cached.
      if (state.hasMoreLocal) {
        _pages = page;
        emit(state.copyWith(isLoadingMore: false));
        _watch();
      } else {
        emit(
          state.copyWith(isLoadingMore: false, loadMoreFailure: () => failure),
        );
      }
    }
  }

  Future<void> retryLoadMore() {
    emit(state.copyWith(loadMoreFailure: () => null));
    return loadMore();
  }

  void search(String text) {
    _debounce?.cancel();
    _debounce = Timer(searchDebounce, () => _applyQuery(text.trim()));
  }

  Future<void> delete(int id) => _deleteContact(id);

  Future<void> _fetchFirstPage() async {
    final generation = ++_listGeneration;
    emit(
      state.copyWith(
        isFetching: true,
        isLoadingMore: false,
        failure: () => null,
        loadMoreFailure: () => null,
      ),
    );
    try {
      final hasMore = await _fetchPage(1, pageSize: pageSize);
      if (isClosed || generation != _listGeneration) return;
      _pages = 1;
      emit(state.copyWith(isFetching: false, hasMoreRemote: hasMore));
      _watch();
    } on Failure catch (failure) {
      if (isClosed || generation != _listGeneration) return;
      emit(state.copyWith(isFetching: false, failure: () => failure));
    }
  }

  void _applyQuery(String query) {
    if (query == state.query) return;
    _searchGeneration++;
    emit(state.copyWith(query: query, isSearching: false));
    _watch();
    if (query.isNotEmpty) unawaited(_searchServer(query));
  }

  /// Adds server matches to local storage. A late response cannot show stale
  /// rows, because the screen only ever shows local matches for [state.query].
  Future<void> _searchServer(String query) async {
    final generation = _searchGeneration;
    if (!await _networkInfo.isOnline) return;
    if (isClosed || generation != _searchGeneration) return;
    emit(state.copyWith(isSearching: true));
    try {
      await _searchContacts.fetchRemote(query);
    } on Failure {
      // Local matches are already on screen.
    }
    if (isClosed || generation != _searchGeneration) return;
    emit(state.copyWith(isSearching: false));
  }

  void _watch() {
    unawaited(_contacts?.cancel());
    final query = state.query;
    if (query.isNotEmpty) {
      _contacts = _searchContacts
          .watch(query)
          .listen((contacts) => emit(state.copyWith(contacts: contacts)));
      return;
    }
    final window = _pages * pageSize;
    // One extra row tells us whether storage holds more than the window.
    _contacts = _watchContacts(limit: window + 1).listen(
      (contacts) => emit(
        state.copyWith(
          contacts: contacts.take(window).toList(),
          hasMoreLocal: contacts.length > window,
        ),
      ),
    );
  }

  void _onConnectivity(bool isOnline) {
    emit(state.copyWith(isOffline: !isOnline));
    if (!isOnline) return;

    emit(state.copyWith(loadMoreFailure: () => null));
    if (state.failure != null) unawaited(_fetchFirstPage());
    if (state.query.isNotEmpty) unawaited(_searchServer(state.query));
  }

  @override
  Future<void> close() async {
    _debounce?.cancel();
    await _contacts?.cancel();
    await _queue?.cancel();
    await _connectivity?.cancel();
    return super.close();
  }
}
