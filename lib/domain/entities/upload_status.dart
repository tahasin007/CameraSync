enum UploadStatus {
  pending,
  uploading,
  uploaded,
  failedNoInternet,
  failedLowBandwidth,
  failedServerError;

  String get databaseValue => switch (this) {
    UploadStatus.pending => 'PENDING',
    UploadStatus.uploading => 'UPLOADING',
    UploadStatus.uploaded => 'UPLOADED',
    UploadStatus.failedNoInternet => 'FAILED_NO_INTERNET',
    UploadStatus.failedLowBandwidth => 'FAILED_LOW_BANDWIDTH',
    UploadStatus.failedServerError => 'FAILED_SERVER_ERROR',
  };

  static UploadStatus fromDatabase(String value) =>
      UploadStatus.values.firstWhere(
        (status) => status.databaseValue == value,
        orElse: () => UploadStatus.pending,
      );

  bool get isRetryable => this != uploaded && this != uploading;
}
