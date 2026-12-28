# Architecture

CameraSync has three layers, plus a small `app` folder that connects them. For what the app does and how to run it, see the [README](../README.md).

## Layers

```mermaid
flowchart LR
    presentation["presentation<br/>screens, Cubits"] --> domain["domain<br/>models, interfaces"]
    data["data<br/>SQLite, camera, files, uploads"] --> domain
```

`domain` is plain Dart. It declares interfaces, `data` implements them, and [app_dependencies.dart](../lib/app/app_dependencies.dart) connects the two.

Three Cubits hold the screen state:

- `CameraCubit`: the camera and the photos waiting in the tray.
- `PendingUploadsCubit`: the list of batches.
- `SyncCubit`: upload progress. It also starts a sync when the app opens and when the network changes.

## How an upload works

```mermaid
flowchart LR
    photo[Take photos] --> save[Save batch in SQLite] --> claim[Claim batch] --> upload[Upload each photo]
    upload -->|success| done[Mark uploaded, delete files]
    upload -->|failure| wait[Keep batch, retry later]
    wait --> claim
```

1. The batch is saved before anything is sent, so closing the app cannot lose it.
2. `SyncCoordinator` runs one request at a time. Anything requested during a sync waits its turn.
3. It *claims* the batch by changing its status to uploading. Only a waiting batch can be claimed, so two syncs cannot upload the same one.
4. On success the photo files are deleted. On failure the batch stays in the queue.

A waiting batch is retried when the app opens, the network changes, the user taps **Retry**, or the background worker runs.

## Why it works this way

- **Claims expire after two minutes.** If Android stops the app during an upload, the batch would otherwise stay "uploading" forever. The claim is renewed after each photo, so a long upload is not mistaken for a stopped one. A single photo that takes longer than two minutes would need a longer limit.
- **The background worker does not schedule itself.** Replacing its own task would cancel it mid-upload. It reports that a retry is needed, and Workmanager runs it again with increasing delays.
- **The app and the background worker share one database connection.** sqflite runs all database calls on one thread, so with two connections, one waiting for a lock would also block the one holding it. Keep `rollbackActiveTransactionOnOpen` off in `AppDatabase`: otherwise the worker undoes whatever the app is saving when it connects.
- **The worker notifies the UI through a named port.** It runs in a separate isolate and shares only the database with the app. `QueueChangeBus` tells the UI to reload.
- **Unsent photos are found by comparing files with the database.** A photo file that is in no batch goes back in the tray when the app opens.
- **The camera closes when the app leaves the screen.** Android reports this in several steps, so `CameraCubit` must handle being paused more than once.

Android decides when background work runs. Battery saving can delay it.

## Where to change things

Paths are relative to `lib/`.

| To change | Edit |
|---|---|
| Upload to a real server | Implement `domain/services/upload_service.dart`, then use it in `app/app_dependencies.dart` |
| Retry timing | `data/sync/workmanager_sync_scheduler.dart` |
| Claim time limit | `claimTimeout` in `data/sync/sync_coordinator.dart` |
| Camera quality | `data/repositories/camera_repository_impl.dart` |
| Database fields | `data/local/app_database.dart`. Raise the version and add an `onUpgrade` step, or existing installs will break. |

Tests are in `test/`. They use a real in-memory SQLite database and the fakes in `fakes.dart`.
