<img src="assets/branding/entries-icon.png" alt="" width="72" align="right">

# EntryNote

**An offline-first workspace for personal notes, plans, and reference material.**

EntryNote is a Flutter app for keeping everyday information in one place. A single entry can hold a recipe with photos, a checklist for the week, a vocabulary table, or a voice recording. The workspace runs on local SQLite storage, so entries stay available offline. An optional Google Drive connection keeps a workspace in sync across devices.

[Explore the interface](#screenshots) · [Run locally](#run-locally) · [See how it works](#architecture)

## Screenshots

| Workspace | Entry editor | Appearance |
| :---: | :---: | :---: |
| <img src="docs/screenshots/home.png" width="220" alt="EntryNote workspace with a grid of sample entries, search, and category shortcuts"> | <img src="docs/screenshots/editor.png" width="220" alt="Entry editor with formatting controls and options for image, audio, and file attachments"> | <img src="docs/screenshots/appearance.png" width="220" alt="Dark-mode settings with display language, brightness, and color themes"> |

| Search filters | Photo background |
| :---: | :---: |
| <img src="docs/screenshots/filters.png" width="240" alt="Filter sheet with sorting, date range, and attachment type options"> | <img src="docs/screenshots/photo-background.png" width="240" alt="EntryNote workspace with an autumn photo background and a test ad banner"> |

The gallery uses sample entries. The photo background screenshot is from the project report.

## Features

- **Organize and find entries.** Group related notes into nested categories, pin important entries, mark favorites, and search by title or text. Filter by creation date and content type, or sort by title, date, or last edit.
- **Write and attach.** Mix text, lists, checklists, and editable tables in a single entry. Attach photos, audio, videos, or documents. Tick checklist items in reading mode, swipe through attached photos, and keep listening after leaving an entry with the mini-player and its playback-speed controls.
- **Protect private information.** Store sensitive text, usernames, and passwords in an encrypted block within an entry. Open it with the EntryNote password or supported device authentication.
- **Switch workspaces.** Keep personal Google workspaces and the local guest workspace separate on a device. When connecting an account, choose whether to move existing guest entries to it.
- **Make it your own.** Use light, dark, or system appearance, pick a color palette, and set a photo background. The interface supports English, Ukrainian, Spanish, German, and Polish.

## Google Drive sync

Google sign-in enables manual and automatic sync for entries, categories, and attachments. EntryNote stores workspace snapshots in the app-specific `appDataFolder` on Drive. The merge process applies deletions and preserves both versions when regular entry text conflicts.

<img src="docs/screenshots/sync.png" alt="Google Drive profile panel with auto-sync, last sync status, and a Sync now button" width="340">

## Run locally

Install a Flutter SDK with a Dart version compatible with [pubspec.yaml](pubspec.yaml), then connect a device or start an emulator. From the repository root:

```sh
flutter pub get
flutter devices
flutter run
```

Select **Continue offline** to explore the app locally. To open a separate demo workspace populated with English and Ukrainian examples, including recipes, checklists, and a vocabulary table:

```sh
flutter run -t test/tools/run_test_workspace.dart
```

The **Entries — Test workspace** launch configuration in VS Code runs the same demo and uses a separate local database.

## Architecture

EntryNote groups code by feature and separates UI state, domain operations, and persistence. When an entry is saved, [`EntryCubit`](lib/features/entry/presentation/cubit/entry_cubit.dart) calls [`CreateEntry`](lib/features/entry/domain/usecases/create_entry.dart), which validates the entry and delegates persistence to the repository. SQLite handles storage and schema migrations. The Drive module handles snapshot creation and merging independently of the editor.

| Area | Where to look |
| --- | --- |
| App setup, themes, and localizations | [`lib/app`](lib/app), [`lib/core/theme`](lib/core/theme), [`lib/l10n`](lib/l10n) |
| Entry and category UI, domain, and data layers | [`lib/features/entry`](lib/features/entry), [`lib/features/category`](lib/features/category) |
| Local profiles and SQLite migrations | [`lib/core/database`](lib/core/database) |
| Encrypted private blocks | [`PrivateContentStore`](lib/core/security/private_content_store.dart) |
| Google sign-in, guest transfer, and snapshot reconciliation | [`lib/features/cloud_sync`](lib/features/cloud_sync) |

The [`lab12-patterns` branch](https://github.com/Yanohi7/flutter_application_1/tree/lab12-patterns) includes a Strategy-pattern refactor for entry sorting.

## Integrations and checks

The offline workspace is available without service credentials. Configure the integrations for the target build as needed.

| Integration | Build setup |
| --- | --- |
| Google Drive | Enable the Drive API and configure a Google OAuth client for the target platform. |
| AdMob | Android and iOS support adaptive banners and rewarded ads. Debug builds use test ads by default. Live ads require platform-specific app and ad unit IDs. |
| RevenueCat | The Android Premium dialog supports purchasing and restoring a lifetime entitlement. Configure `REVENUECAT_SDK_KEY` and `REVENUECAT_ENTITLEMENT_ID`. Debug builds support RevenueCat Test Store. |

The automated suite covers entry editing, queries, database migrations, and workspace synchronization.

```sh
flutter analyze
flutter test
```
