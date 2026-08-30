sealed class CameraFailure implements Exception {
  const CameraFailure();
}

class CameraPermissionFailure extends CameraFailure {
  const CameraPermissionFailure({required this.permanentlyDenied});
  final bool permanentlyDenied;
}

class CameraUnavailableFailure extends CameraFailure {
  const CameraUnavailableFailure();
}
