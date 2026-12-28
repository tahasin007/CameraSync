import '../entities/batch_image.dart';
import '../entities/upload_result.dart';

abstract interface class UploadService {
  Future<UploadResult> uploadImage(BatchImage image);
}
