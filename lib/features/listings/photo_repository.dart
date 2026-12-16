import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../marketplace/models.dart';

/// Selects local photos. Uploading them is a separate storage responsibility.
abstract interface class PhotoPickerRepository {
  Future<List<ListingPhoto>> pick({required bool camera});
}

class ImagePickerPhotoRepository implements PhotoPickerRepository {
  ImagePickerPhotoRepository({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<List<ListingPhoto>> pick({required bool camera}) async {
    final files = camera
        ? [
            await _picker.pickImage(
              source: ImageSource.camera,
              maxWidth: 1600,
              imageQuality: 82,
            ),
          ].whereType<XFile>().toList()
        : await _picker.pickMultiImage(maxWidth: 1600, imageQuality: 82);
    return Future.wait(
      files
          .take(8)
          .map(
            (file) async =>
                ListingPhoto(name: file.name, bytes: await file.readAsBytes()),
          ),
    );
  }
}

final photoPickerProvider = Provider<PhotoPickerRepository>(
  (ref) => ImagePickerPhotoRepository(),
);
