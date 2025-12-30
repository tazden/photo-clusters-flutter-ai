import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:photo_manager/photo_manager.dart';

class ImageLabelingService {
  ImageLabelingService({double confidenceThreshold = 0.55})
      : _labeler = ImageLabeler(
          options: ImageLabelerOptions(confidenceThreshold: confidenceThreshold),
        );

  final ImageLabeler _labeler;
  final Map<String, List<ImageLabel>> _cache = {};

  Future<List<ImageLabel>> labelsFor(AssetEntity asset) async {
    final key = asset.id;
    final cached = _cache[key];
    if (cached != null) return cached;

    final file = await asset.file;
    if (file == null) {
      _cache[key] = const [];
      return const [];
    }

    final input = InputImage.fromFilePath(file.path);
    final labels = await _labeler.processImage(input);
    _cache[key] = labels;
    return labels;
  }

  /// Best label name (highest confidence) or null.
  Future<String?> bestLabelName(AssetEntity asset) async {
    final labels = await labelsFor(asset);
    if (labels.isEmpty) return null;
    labels.sort((a, b) => b.confidence.compareTo(a.confidence));
    return labels.first.label;
  }

  void dispose() {
    _labeler.close();
  }
}
