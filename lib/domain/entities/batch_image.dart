import 'package:equatable/equatable.dart';

class BatchImage extends Equatable {
  const BatchImage({
    required this.id,
    required this.batchId,
    required this.localPath,
    required this.createdAt,
  });
  final String id;
  final String batchId;
  final String localPath;
  final DateTime createdAt;

  @override
  List<Object?> get props => [id, batchId, localPath, createdAt];
}
