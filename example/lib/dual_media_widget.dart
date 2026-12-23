import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:media_asset_optimizer/media_asset_optimizer.dart' as mao;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

class DualMediaWidget extends StatelessWidget {
  const DualMediaWidget({super.key, required this.changedAsset});

  final mao.ChangedAsset changedAsset;

  @override
  Widget build(BuildContext context) {
    final ext = mao.AssetPath.extension(changedAsset.relativePath);
    final mediaType =
        mao.imageExtensions.contains(ext)
            ? mao.AssetType.image
            : mao.videoExtensions.contains(ext)
            ? mao.AssetType.video
            : mao.AssetType.audio;

    final assets = switch (mediaType) {
      mao.AssetType.image => [
        LabelledImage(
          url: changedAsset.relativePath,
          title: 'Original',
          size: changedAsset.fileSizeChanged.before,
        ),
        LabelledImage(
          url: changedAsset.outputPath,
          title: 'Compressed',
          size: changedAsset.fileSizeChanged.after,
        ),
      ],
      mao.AssetType.video => [
        LabelledVideo(
          url: changedAsset.relativePath,
          title: 'Original',
          size: changedAsset.fileSizeChanged.before,
        ),
        LabelledVideo(
          url: changedAsset.outputPath,
          title: 'Compressed',
          size: changedAsset.fileSizeChanged.after,
        ),
      ],
      mao.AssetType.audio => [
        LabelledAudio(
          url: changedAsset.relativePath,
          title: 'Original',
          size: changedAsset.fileSizeChanged.before,
          autoplay: true,
        ),
        LabelledAudio(
          url: changedAsset.outputPath,
          title: 'Compressed',
          size: changedAsset.fileSizeChanged.after,
          autoplay: false,
        ),
      ],
      _ => throw UnimplementedError(),
    };

    return Padding(
      padding: EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        spacing: 8,
        children: [assets[0], SizedBox(height: 40), assets[1]],
      ),
    );
  }
}

class LabelledImage extends StatelessWidget {
  const LabelledImage({
    super.key,
    required this.url,
    required this.title,
    required this.size,
  });

  final String? url;
  final String title;
  final int? size;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8.0,
      children: [
        Text(
          '$title (${size == null ? '' : size!.toStorageString()})',
          style: CupertinoTheme.of(context).textTheme.textStyle,
        ),
        Image.asset(
          url ?? '',
          width: double.infinity,
          height: context.getMediaHeight(),
          fit: BoxFit.fitHeight,
          errorBuilder:
              (ctx, _, st) =>
                  Center(child: Icon(Icons.error_outline_outlined, size: 12.0)),
        ),
      ],
    );
  }
}

class LabelledVideo extends StatefulWidget {
  const LabelledVideo({
    super.key,
    required this.url,
    required this.title,
    required this.size,
  });

  final String? url;
  final String title;
  final int? size;

  @override
  State<LabelledVideo> createState() => _LabelledVideoState();
}

class _LabelledVideoState extends State<LabelledVideo> {
  final player = Player();
  late final controller = VideoController(player);

  @override
  void initState() {
    super.initState();
    player.open(Media('asset:///${widget.url}'));
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8.0,
      children: [
        Text(
          '${widget.title} (${widget.size == null ? '' : widget.size!.toStorageString()})',
          style: CupertinoTheme.of(context).textTheme.textStyle,
        ),
        SizedBox(
          width: double.infinity,
          height: context.getMediaHeight(),
          child: Video(controller: controller, fit: BoxFit.contain),
        ),
      ],
    );
  }
}

class LabelledAudio extends StatefulWidget {
  const LabelledAudio({
    super.key,
    required this.url,
    required this.title,
    required this.size,
    this.autoplay = false,
  });

  final String? url;
  final String title;
  final int? size;
  final bool autoplay;

  @override
  State<LabelledAudio> createState() => _LabelledAudioState();
}

class _LabelledAudioState extends State<LabelledAudio> {
  final player = Player();
  late final controller = VideoController(player);

  @override
  void initState() {
    super.initState();
    player.open(Media('asset:///${widget.url}'), play: widget.autoplay);
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8.0,
      children: [
        Text(
          '${widget.title} (${widget.size == null ? '' : widget.size!.toStorageString()})',
          style: CupertinoTheme.of(context).textTheme.textStyle,
        ),
        SizedBox(
          width: double.infinity,
          height: context.getMediaHeight(),
          child: Video(controller: controller),
        ),
      ],
    );
  }
}

extension GetMediaHeight on BuildContext {
  double getMediaHeight() {
    final screenHeight = MediaQuery.of(this).size.height;
    return screenHeight < 600 ? screenHeight * 0.22 : screenHeight * 0.25;
  }
}

extension DoubleStorageFormatter on int {
  /// Converts a double value representing bytes into a human-readable string
  /// with 'b', 'MB', or 'GB' appended as appropriate.
  String toStorageString() {
    // Handle negative values or exactly 0 bytes
    if (this <= 0) return '0 b';

    const int gb = 1000 * 1000 * 1000;
    const int mb = 1000 * 1000;
    const int kb = 1000;

    if (this >= gb) {
      double value = this / gb;
      return '${value.toStringAsFixed(1)} GB';
    } else if (this >= mb) {
      double value = this / mb;
      return '${value.toStringAsFixed(1)} MB';
    } else if (this >= kb) {
      double value = this / kb;
      return '${value.toStringAsFixed(1)} KB';
    } else {
      // Formats as an integer string if it's a whole number,
      // otherwise keeps it as a regular double string for the raw bytes.
      return '${toInt()} b';
    }
  }
}
