import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:path/path.dart' as p;

enum AssetType { image, video, audio, unkown }

class AssetUtils {
  static List<String> get allExtensions =>
      imageExtensions + videoExtensions + audioExtensions;

  static const imageExtensions = [
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.webp',
    '.tif',
    '.tiff',
    '.bmp',
    '.ico',
  ];

  static const videoExtensions = [
    '.mp4',
    '.m4v',
    '.mov',
    '.3gp',
    '.3g2',
    '.webm',
  ];

  static const audioExtensions = [
    '.m4a',
    '.mp3',
    '.ogg',
    '.opus',
    '.wav',
    '.aac',
  ];

  static bool isImage(String path) =>
      imageExtensions.contains(p.extension(path, 2));
  static bool isVideo(String path) =>
      videoExtensions.contains(p.extension(path, 2));
  static bool isAudio(String path) =>
      audioExtensions.contains(p.extension(path, 2));
  static bool isMedia(String path) =>
      isImage(path) || isVideo(path) || isAudio(path);

  static AssetType getAssetType(String path) =>
      isImage(path)
          ? AssetType.image
          : isVideo(path)
          ? AssetType.video
          : isAudio(path)
          ? AssetType.audio
          : AssetType.unkown;

  static String getResolvedOutputPath(
    String projectRoot,
    String? outputDir,
    String assetRelativePath, {
    bool relative = false,
  }) {
    if (outputDir == null) {
      return assetRelativePath;
    }
    final relativePath =
        p.isAbsolute(assetRelativePath)
            ? p.relative(assetRelativePath, from: projectRoot)
            : assetRelativePath;

    final fullAssetPath = p.join(outputDir, relativePath);
    return !relative
        ? fullAssetPath
        : p.relative(fullAssetPath, from: projectRoot);
  }

  static AssetPath getResolvedOutputPath2(
    String projectRoot,
    AssetPath? outputDir,
    AssetPath assetPath,
  ) {
    if (outputDir == null) {
      return assetPath;
    }
    final fullAssetPath = p.join(outputDir.absolute, assetPath.relative);
    return AssetPath(
      absolute: fullAssetPath,
      relative: p.relative(fullAssetPath, from: projectRoot),
      projectRoot: projectRoot,
    );
  }
}
