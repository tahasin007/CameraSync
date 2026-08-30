import 'package:equatable/equatable.dart';

import 'batch_image.dart';
import 'upload_status.dart';

class Batch extends Equatable {
  const Batch({
    required this.id,
    required this.createdAt,
    required this.status,
    required this.retryCount,
    required this.images,
    this.lastAttemptAt,
  });
  final String id;
  final DateTime createdAt;
  final UploadStatus status;
  final DateTime? lastAttemptAt;
  final int retryCount;
  final List<BatchImage> images;

  @override
  List<Object?> get props => [
    id,
    createdAt,
    status,
    lastAttemptAt,
    retryCount,
    images,
  ];
}
