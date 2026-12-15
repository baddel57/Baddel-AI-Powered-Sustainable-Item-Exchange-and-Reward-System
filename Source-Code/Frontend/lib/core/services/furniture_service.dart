import 'api_service.dart';

class FurnitureService {
  static Future<int> createDraft() async {
    final response = await ApiService.post('/furniture', {});

    final id = int.tryParse(response['furniture']['furniture_id'].toString());

    if (id == null || id <= 0) {
      throw const ApiException('Invalid furniture ID.');
    }

    return id;
  }

  static Future<dynamic> uploadPhoto(
    int furnitureId,
    List<int> bytes,
    String filename,
  ) {
    return ApiService.uploadImage(
      '/furniture/$furnitureId/images',
      bytes: bytes,
      filename: filename,
    );
  }

  static Future<dynamic> getFurniture(int furnitureId) {
    return ApiService.get('/furniture/$furnitureId');
  }

  static Future<dynamic> getAllFurniture() {
    return ApiService.get('/furniture');
  }

  static Future<dynamic> getImages(int furnitureId) {
    return ApiService.get('/furniture/$furnitureId/images');
  }

  static Future<dynamic> deleteDraft(int furnitureId) {
    return ApiService.delete('/furniture/$furnitureId');
  }

  static Future<dynamic> deleteImage(int furnitureId, int imageId) {
    return ApiService.delete('/furniture/$furnitureId/images/$imageId');
  }
}
