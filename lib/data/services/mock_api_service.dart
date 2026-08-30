import '../../domain/entities/batch_image.dart';
import '../../domain/entities/upload_result.dart';

class MockApiService {
  MockApiService({this.outcome = UploadResult.success});
  final UploadResult outcome;

  Future<UploadResult> uploadImage(BatchImage image) async {
    await Future<void>.delayed(const Duration(milliseconds: 650));
    return outcome;
  }
}
