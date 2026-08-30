# CameraSync

CameraSync is an Android-only Flutter camera application built around an offline-first upload queue. Users can capture one or more photos, review or remove staged images, save them as a batch, and attempt an upload immediately. Failed batches remain available for manual or automatic retry, while successful batch metadata is retained and its local image files are removed.

Uploads are simulated by a deterministic mock service because the project has no real backend. When a network is available, the default outcome is success; low-bandwidth and server-error outcomes remain data-layer options for development and demonstration.

## Project Structure and Approach

CameraSync follows Clean/Layered Architecture with Cubit-based presentation state management. UI widgets communicate with Cubits and domain contracts, while SQLite, camera, connectivity, mock-upload, and Workmanager details remain in the data layer.

```text
lib/
|-- app/
|   |-- app_dependencies.dart             Foreground dependency composition
|   `-- background_dependencies.dart      Worker-safe dependency composition
|-- domain/
|   |-- entities/                         Batch, image, status, and result models
|   |-- failures/                         Domain-level failure types
|   |-- repositories/                     Camera, batch, connectivity, and sync contracts
|   `-- services/                         Background scheduling contract
|-- data/
|   |-- local/                            SQLite database and schema
|   |-- repositories/                     Repository implementations
|   |-- services/                         Deterministic mock upload service
|   `-- sync/                             Serialized sync coordinator and Workmanager scheduler
|-- presentation/
|   |-- camera/                           Camera screen and CameraCubit
|   |-- pending/                          Upload queue screen and PendingUploadsCubit
|   `-- sync/                             SyncCubit and synchronization state
`-- main.dart                             App startup, providers, and worker callback
```

The main Cubits are:

- `CameraCubit`: manages permission and camera initialization, capture staging, removal, zoom, focus, and camera lifecycle.
- `PendingUploadsCubit`: observes persisted batch history, creates batches transactionally, and reports local queue failures.
- `SyncCubit`: exposes synchronization activity, overall batch progress, and manual retry commands.

### Offline-first upload flow

```text
Capture one or more images
        |
Create a batch
        |
Persist batch and image metadata in SQLite
        |
Attempt upload
        |
        |-- Success: mark UPLOADED and delete local image files
        `-- Failure: retain the batch and files in the pending queue
                              |
                    retry manually, when connectivity
                    returns, or through Workmanager
```

A single captured image is a valid one-image batch, so both single-image and multi-image uploads use the same reliable workflow. Batch and image records are written in one SQLite transaction before the staging tray is cleared.

The shared synchronization coordinator serializes foreground attempts to prevent duplicate uploads. It records attempt time and retry count, reports per-image and overall progress, recovers interrupted `UPLOADING` work, debounces connectivity changes, and schedules constrained Workmanager retries as an Android safety net. Background dependencies are constructed independently and do not initialize camera services.

Android background work is best-effort: Doze mode, battery optimization, OEM policies, and scheduler constraints can delay execution. Connectivity indicates network availability rather than guaranteed internet quality.

## Generative AI Usage

Generative AI was used as a development assistant for architecture planning, Flutter implementation, SQLite and Workmanager troubleshooting, camera lifecycle review, retry-concurrency analysis, UX refinement, and documentation. Its suggestions were reviewed against the project requirements and validated with formatting, static analysis, and Android builds.

Essential prompts included:

- "Implement an Android-only Flutter camera app using Clean/Layered Architecture, BLoC/Cubit, SQLite persistence, local image storage, connectivity retries, and Workmanager."
- "Capture multiple removable photos, persist them as one batch before uploading, and allow a single image to use the same batch workflow."
- "If an upload succeeds, retain its metadata and delete its local files; if it fails, keep it in pending uploads and retry when internet connectivity returns."
- "Review why saving a batch sometimes reports that photos are still staged and why the local upload queue sometimes cannot refresh."
- "Prevent overlapping retry triggers, infinite retry loops, and batches being left in the UPLOADING state after an unexpected failure."
- "Review the project for Flutter design principles and separate repository contracts, implementations, background scheduling, Cubits, and widgets into focused files."
- "Handle camera pause and resume safely, dispose partially initialized controllers, coalesce zoom requests, and normalize tap-to-focus coordinates for a cropped preview."

## How to Run

### Prerequisites

- Current stable Flutter SDK
- Android Studio and Android SDK
- JDK 17 or newer
- Android 7.0 (API 24) or newer device/emulator
- A physical Android device is recommended for complete camera testing

Confirm the Flutter installation before continuing:

```bash
flutter doctor
```

### Clone and launch

```bash
git clone <repository-url>
cd camera_sync
flutter pub get
flutter run
```

Select an Android target when prompted and grant camera permission on first launch. The application does not configure or support an iOS target.

### Build a debug APK

```bash
flutter build apk --debug
```

The resulting APK is generated at:

```text
build/app/outputs/flutter-apk/app-debug.apk
```

## Screenshots

<p align="center">
  <img src="./assets/camera_main.png" alt="Home screen showing scheduled apps" width="200" height="420"/>
  <img src="./assets/upload_screen.png" alt="Edit screen for modifying a scheduled app" width="200" height="420"/> 
</p>