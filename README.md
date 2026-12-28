# CameraSync

An Android camera app that never loses a photo to a bad connection. Take one or more photos and upload them as a batch. If you are offline, the batch waits on your phone and uploads by itself when the connection returns.

There is no real server yet: uploads are simulated and always succeed while the device is online.

<p align="center">
  <img src="./assets/camera_main.png" alt="Camera screen with photos ready to upload" width="200"/>
  <img src="./assets/upload_screen.png" alt="Uploads screen showing batch status" width="200"/>
</p>

## How to use

1. Allow camera access, then tap the shutter button to take photos. Tap the preview to focus, or pinch to zoom.
2. Tap **✕** on a photo to remove it, or **Upload** to send them all.
3. Tap the cloud icon to see your uploads. You can retry failed batches or clear finished ones.

Photos you have not uploaded yet are still there if the app closes. After a successful upload, the app deletes its copies of the photos.

## Run the app

You need the Flutter SDK, Android Studio, JDK 17 or newer, and a device or emulator with Android 7.0 or newer. iOS is not supported.

```bash
flutter pub get
flutter run                  # run on a connected device
flutter test                 # run the unit tests
flutter build apk --debug    # build the APK
```

## How the code is organized

Built with Flutter, Cubit (`flutter_bloc`), SQLite, and Workmanager.

```text
lib/
├── presentation/   Screens and Cubits
├── domain/         Models and interfaces
├── data/           Database, camera, photo files, and uploads
└── app/            Startup and background worker
```

To connect a real server, implement [UploadService](lib/domain/services/upload_service.dart) and use it in place of `MockApiService` in [app_dependencies.dart](lib/app/app_dependencies.dart).

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how the app works and why.
