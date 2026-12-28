import '../../domain/entities/batch_image.dart';
import '../../domain/entities/upload_result.dart';
import '../../domain/services/upload_service.dart';

class MockApiService implements UploadService {
  MockApiService({this.outcome = UploadResult.success});
  final UploadResult outcome;

  @override
  Future<UploadResult> uploadImage(BatchImage image) async {
    await Future<void>.delayed(const Duration(milliseconds: 650));
    return outcome;
  }
}
