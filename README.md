# Contacts Manager

An offline-first contacts app in Flutter, built on [dummyjson.com/users](https://dummyjson.com/docs/users).
Every screen reads from a local database. Changes are saved there first, queued, and sent when there is a connection.

**Demo (75 s):** [docs/demo.mp4](docs/demo.mp4). It shows paging, search online and offline, create, edit and delete while offline, and the queue syncing on reconnect.

**Download:** [contacts-manager-debug.apk](https://github.com/inderjeet20/meru-assignment/releases/download/v1.0.0/contacts-manager-debug.apk) (Android, debug build, 165 MB)

## Screenshots

<table>
  <tr>
    <th>Contact list</th>
    <th>Detail</th>
    <th>Form validation</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/1-list.png" width="240" alt="Contact list"></td>
    <td><img src="docs/screenshots/2-detail.png" width="240" alt="Detail"></td>
    <td><img src="docs/screenshots/3-validation.png" width="240" alt="Form validation"></td>
  </tr>
  <tr>
    <th>Offline, pending sync</th>
    <th>Sync queue</th>
    <th>Dark theme</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/4-offline.png" width="240" alt="Offline, pending sync"></td>
    <td><img src="docs/screenshots/5-sync-queue.png" width="240" alt="Sync queue"></td>
    <td><img src="docs/screenshots/6-dark.png" width="240" alt="Dark theme"></td>
  </tr>
</table>

## Setup and run

Built with **Flutter 3.50.3** (stable), **Dart 3.14.3**, JDK 17. Tested on an Android 15 (API 35) emulator.

```sh
flutter pub get
flutter run                  # on a connected device or emulator
flutter build apk --debug    # build/app/outputs/flutter-apk/app-debug.apk
```

The Drift code is committed. After changing a table, regenerate it with `dart run build_runner build`.

## Tests

```sh
flutter test
```

62 tests: repository, sync engine, remote error mapping, validation, widgets and layout. The server is mocked and the database is a real in-memory SQLite, so the queue logic is tested against real transactions.

**Coverage** (`flutter test --coverage`): data and domain layers **about 95%** of lines, the whole app about 87%. These exclude generated code and the Drift table declarations, which never execute.

A GitHub Actions workflow that checks formatting, analysis and tests is in [docs/ci.yml](docs/ci.yml). It is **not active yet**: it runs once copied to `.github/workflows/ci.yml`.

## Architecture

```mermaid
flowchart TD
  subgraph Presentation
    W[Screens] --> C[Cubits]
  end
  subgraph Domain
    U[Use cases] --> I[ContactRepository / SyncRepository]
  end
  subgraph Data
    R[ContactRepositoryImpl] --> L[(Drift: contacts + queue)]
    R --> A[Dio remote source]
    S[SyncEngine] --> L
    S --> A
  end
  C --> U
  I -. implemented by .-> R
  I -. implemented by .-> S
  L -- streams --> C
```

```
lib/
  app/            DI, router, root widget
  core/           typed failures, connectivity, routes, theme
  features/contacts/
    domain/       entities, repository interfaces, use cases, validators
    data/         local (Drift), remote (Dio), repository, sync engine
    presentation/ list, detail, form, sync queue, shared widgets
```

- **One direction of data.** A network response is written to the database, and the database stream updates the screen. No widget or cubit ever renders a response.
- **Dependency injection** uses `get_it`. Only `app/di.dart` and `app/router.dart` touch the container; everything else receives dependencies through constructors.
- **Errors** are a sealed `Failure` type. `dio` exceptions stop at the remote data source.
- **Routing** uses `go_router`, with all paths in one file.

### Choices

| Choice | Why |
|---|---|
| **Cubit** (`flutter_bloc`) | Explicit states that are easy to test, without the event boilerplate of full Bloc, which these screens do not need. |
| **Drift** (SQLite) | Queries are streams, which fits "the database is the source of truth", and a contact and its queue entry can be written in one transaction. |
| **Dio** | Per-phase timeouts and request cancellation for superseded searches. |
| Hand-written models + `equatable` | The models are small; code generation is used only where it pays off (the database). |

## How sync works

Each local change writes the contact **and** a queue entry in one transaction. There is **at most one entry per contact**, so new changes merge into the waiting one:

| Waiting | New change | Result |
|---|---|---|
| nothing | create / edit / delete | create / update / delete |
| create (unsent) | edit | still one create, carrying the latest values |
| create (unsent) | delete | entry and contact removed; nothing is sent |
| update | edit | one update |
| update | delete | one delete |

The engine sends entries oldest first. It runs at app start, when the connection returns, after each change, when a retry is due, on pull-to-refresh and from the sync queue screen. Only one run is active at a time.

**Retries.** Delays double: 2 s, 4 s, 8 s, 16 s. After 5 attempts the entry is marked *failed*.

| Error | Handling |
|---|---|
| Timeout, 5xx, 408, 429 | retried with backoff; other contacts carry on |
| Other 4xx | failed immediately, since resending cannot help |
| Connection lost | run stops; no attempt is used up |

Failed changes show on the row, in a banner and on the **Sync queue** screen, where each can be retried or discarded. Discarding restores the server's version.

## Conflict and ordering cases

**Edit then delete while offline.** The two merge into a single delete. The edit is never sent, so it cannot arrive after the delete or bring the record back.

**Changing a contact while its request is in flight.** The entry is marked as being sent and has a revision number that each change increases. When the response arrives and the revision has moved, the entry is kept and sent again:

- *Edited during create:* becomes an update, using the new server id.
- *Deleted during create:* the delete is sent once the create returns the id. If the create fails, both are simply removed.

**DummyJSON does not persist writes.** This needed specific handling:

- Every create returns id `209`, so rows are identified by a local id and the server id is not unique.
- `PUT` and `DELETE` on a created contact return 404. For a delete that means "already gone". For an update of a contact created in this app it is treated as success. For any other contact it is reported as a failure.
- A later page fetch returns the old data. Rows with local changes are never overwritten, and deleted rows are kept as hidden tombstones so they do not reappear.

## Edge cases

| Case | Behaviour |
|---|---|
| First launch offline | Offline message with Retry; loads by itself on reconnect; contacts can still be added |
| Connection drops while paging | Cached rows keep scrolling; otherwise a footer with Retry, with no automatic hammering |
| Connection drops while syncing | Queue is kept; no attempts used |
| Typing during a slow search | Debounced 350 ms, previous request cancelled; results are always the local matches for the current text, so a late response cannot replace them |
| Edit or delete an unsynced contact | Merged in the queue (table above) |
| Double-tap Save | Ignored while saving; button disabled |
| App killed mid-request | The entry is released and sent again on next start |
| Long names, emoji, 3× text size, small or landscape screens | Covered by overflow tests |

## Completed, skipped, known issues

**Completed:** all must-have requirements, all listed edge cases, persisted light/dark theme, widget and layout tests.

**Skipped:** an active CI pipeline (the workflow is written but not enabled), sort options, cursor pagination (the API offers only `limit`/`skip`), golden tests, custom illustrations, background sync while the app is closed.

**Known issues**

- If a create reaches the server but the response is lost, it is sent again. A real API would need an idempotency key.
- Records removed on the server are not pruned from the local cache.
- Local edits always win over server data. With a persisting backend I would compare `updatedAt` or a version, and drop tombstones once a delete is confirmed.
- A contact cached by a server search can show in the list before the pages between it and the loaded ones arrive.
- Pages browsed from cache while offline are re-fetched only after a pull-to-refresh.
- A network that is connected but has no internet (captive portal) shows as online; requests then fail and are retried.
- iOS has not been built or tested.

## Assumptions

- First name, email and phone are required; other fields are optional. A phone number has 7 to 15 digits.
- Search matches name and email.
- The app is single-user and single-device.
- Only the fields the app shows are requested (`select=`), so passwords and bank details in DummyJSON's records are never downloaded.
