import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/routing/routes.dart';
import '../../../../core/theme/theme_cubit.dart';
import '../../domain/entities/contact.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/contact_tile.dart';
import '../widgets/status_view.dart';
import 'contact_list_cubit.dart';
import 'contact_list_state.dart';

class ContactListPage extends StatelessWidget {
  const ContactListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: const [_SyncQueueButton(), _ThemeButton()],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add contact',
        onPressed: () => context.push(Routes.newContact),
        child: const Icon(Icons.person_add_alt),
      ),
      body: const SafeArea(top: false, child: _Body()),
    );
  }
}

class _SyncQueueButton extends StatelessWidget {
  const _SyncQueueButton();

  @override
  Widget build(BuildContext context) {
    final (queued, failed) = context.select(
      (ContactListCubit c) => (c.state.queuedChanges, c.state.failedChanges),
    );
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: 'Sync queue',
      onPressed: () => context.push(Routes.syncQueue),
      icon: Badge.count(
        count: queued,
        isLabelVisible: queued > 0,
        backgroundColor: failed > 0 ? colors.error : colors.primary,
        child: const Icon(Icons.sync),
      ),
    );
  }
}

class _ThemeButton extends StatelessWidget {
  const _ThemeButton();

  @override
  Widget build(BuildContext context) {
    final mode = context.watch<ThemeCubit>().state;
    final (icon, label) = switch (mode) {
      ThemeMode.system => (Icons.brightness_auto_outlined, 'system'),
      ThemeMode.light => (Icons.light_mode_outlined, 'light'),
      ThemeMode.dark => (Icons.dark_mode_outlined, 'dark'),
    };
    return IconButton(
      tooltip: 'Theme: $label',
      onPressed: () => context.read<ThemeCubit>().cycle(),
      icon: Icon(icon),
    );
  }
}

class _Banners extends StatelessWidget {
  const _Banners();

  @override
  Widget build(BuildContext context) {
    final (isOffline, failed) = context.select(
      (ContactListCubit c) => (c.state.isOffline, c.state.failedChanges),
    );
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        if (isOffline)
          _Banner(
            icon: Icons.cloud_off,
            text: "You're offline. Changes will sync later.",
            color: colors.secondaryContainer,
          ),
        if (failed > 0)
          _Banner(
            icon: Icons.error_outline,
            text: failed == 1
                ? '1 change failed to sync. Tap to review.'
                : '$failed changes failed to sync. Tap to review.',
            color: colors.errorContainer,
            onTap: () => context.push(Routes.syncQueue),
          ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String text;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    ),
  );
}

class _SearchField extends StatefulWidget {
  const _SearchField();

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ContactListCubit>();
    final isSearching = context.select(
      (ContactListCubit c) => c.state.isSearching,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        children: [
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, value, _) => TextField(
              controller: _controller,
              onChanged: cubit.search,
              // Otherwise focus, and the keyboard, come back after navigating.
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search name or email',
                isDense: true,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _controller.clear();
                          cubit.search('');
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 4,
            child: isSearching ? const LinearProgressIndicator() : null,
          ),
        ],
      ),
    );
  }
}

/// Header and results share one scroll view: at large text sizes the header
/// alone can be taller than a small or landscape screen.
class _Body extends StatelessWidget {
  const _Body();

  /// Distance from the end at which the next page is requested.
  static const _loadAhead = 400.0;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ContactListCubit>();

    bool onMetrics(ScrollMetrics metrics) {
      if (metrics.extentAfter < _loadAhead) cubit.loadMore();
      return false;
    }

    // The metrics listener covers a first page too short to scroll.
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => onMetrics(n.metrics),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) => onMetrics(n.metrics),
        child: RefreshIndicator(
          onRefresh: () => _refresh(context),
          child: BlocBuilder<ContactListCubit, ContactListState>(
            builder: (context, state) => CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverFloatingHeader(
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [_Banners(), _SearchField()],
                    ),
                  ),
                ),
                ..._results(context, state),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _results(BuildContext context, ContactListState state) {
    Widget fill(Widget child) =>
        SliverFillRemaining(hasScrollBody: false, child: child);

    return switch (state.phase) {
      ListPhase.loading => [
        fill(const Center(child: CircularProgressIndicator())),
      ],
      ListPhase.ready => [
        SliverList.builder(
          itemCount: state.contacts!.length,
          itemBuilder: (context, index) => _Row(state.contacts![index]),
        ),
        SliverPadding(
          // Room for the floating button.
          padding: const EdgeInsets.only(bottom: 88),
          sliver: SliverToBoxAdapter(child: _Footer(state)),
        ),
      ],
      ListPhase.error => [
        fill(
          StatusView(
            icon: state.isOffline ? Icons.cloud_off : Icons.error_outline,
            title: state.isOffline
                ? "You're offline"
                : "Couldn't load contacts",
            message: state.isOffline
                ? 'Connect to download contacts. You can still add new ones.'
                : state.failure!.message,
            actionLabel: 'Retry',
            onAction: () => context.read<ContactListCubit>().refresh(),
          ),
        ),
      ],
      ListPhase.empty => [
        fill(
          StatusView(
            icon: state.query.isEmpty ? Icons.people_outline : Icons.search_off,
            title: state.query.isEmpty ? 'No contacts yet' : 'No matches',
            message: state.query.isEmpty
                ? 'Add your first contact with the button below.'
                : 'Nothing matches "${state.query}".',
          ),
        ),
      ],
    };
  }

  Future<void> _refresh(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final failure = await context.read<ContactListCubit>().refresh();
    if (failure != null) {
      messenger.showSnackBar(
        SnackBar(content: Text("Couldn't refresh. ${failure.message}")),
      );
    }
  }
}

class _Row extends StatelessWidget {
  const _Row(this.contact);

  final Contact contact;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ContactListCubit>();
    return Dismissible(
      key: ValueKey(contact.id),
      direction: DismissDirection.endToStart,
      background: ColoredBox(
        color: Theme.of(context).colorScheme.errorContainer,
        child: const Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: EdgeInsets.only(right: 24),
            child: Icon(Icons.delete_outline),
          ),
        ),
      ),
      // Returns false: the row leaves when local storage drops it.
      confirmDismiss: (_) async {
        if (await confirmDelete(context, displayName(contact))) {
          await cubit.delete(contact.id);
        }
        return false;
      },
      child: ContactTile(
        contact: contact,
        onTap: () => context.push(Routes.contact(contact.id)),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer(this.state);

  final ContactListState state;

  @override
  Widget build(BuildContext context) {
    if (state.isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final failure = state.loadMoreFailure;
    if (failure == null || state.query.isNotEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(
            "Couldn't load more. ${failure.message}",
            textAlign: TextAlign.center,
          ),
          TextButton(
            onPressed: context.read<ContactListCubit>().retryLoadMore,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
