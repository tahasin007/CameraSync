enum UploadResult { success, lowBandwidth, serverError }

class SyncProgress {
  const SyncProgress({
    required this.batchId,
    required this.completedImages,
    required this.totalImages,
  });
  final String batchId;
  final int completedImages;
  final int totalImages;
  double get fraction => totalImages == 0 ? 0 : completedImages / totalImages;
}

class SyncActivity {
  const SyncActivity({required this.active});
  final bool active;
}
