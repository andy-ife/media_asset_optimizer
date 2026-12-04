import 'package:media_asset_optimizer/src/io/file_system_client.dart';
import 'package:path/path.dart' as p;

enum AssetType { image, video, audio, unkown }

class AssetUtils {
  static List<String> get allExtensions =>
      imageExtensions + videoExtensions + audioExtensions;

  static const imageExtensions = [
    '.png',
    '.jpg',
    '.jpeg',
    '.jfif',
    '.svg',
    '.tif',
    '.tiff',
    '.gif',
    '.webp',
    '.avif',
    '.bmp',
  ];

  static const videoExtensions = [
    '.mp4',
    '.m4v',
    '.mov',
    '.3gp',
    '.3g2',
    '.mkv',
    '.avi',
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

  static AssetType getAssetType(String path) => isImage(path)
      ? AssetType.image
      : isVideo(path)
      ? AssetType.video
      : isAudio(path)
      ? AssetType.audio
      : AssetType.unkown;

  static bool isCurrentlyUnsupported(String path, FileSystemClient fs) {
    final extension = p.extension(path).toLowerCase();
    final unsupported = ['.webp', '.avif', '.svg', '.mkv', '.avi'];
    if (unsupported.contains(extension)) return true;
    return false;
  }
}
