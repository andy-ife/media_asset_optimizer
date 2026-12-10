/// Represents the result of a compression session by the application
class CompressionResult {
  CompressionResult({
    required this.allMediaAssets,
    required this.assetsForCompression,
    required this.assetsToIgnore,
    required this.assetsForCompressionTree,
    required this.spaceOfMediaAssetsBeforeCompress,
    required this.potentiallySavedSpace,
    required this.spaceOfMediaAssetsAfterCompress,
    required this.quality,
    required this.outputPath,
    required this.hasAnalyzed,
    required this.hasCompressed,
  });

  Set<String> allMediaAssets;
  List<String> assetsForCompression; // by default, these are used assets
  List<String>? assetsToIgnore;
  Map<String, dynamic> assetsForCompressionTree;
  double spaceOfMediaAssetsBeforeCompress;
  double potentiallySavedSpace;
  double? spaceOfMediaAssetsAfterCompress;
  int quality;
  String? outputPath;
  bool hasAnalyzed;
  bool hasCompressed;
}
