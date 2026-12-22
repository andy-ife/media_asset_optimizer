import 'package:flutter/widgets.dart';
import 'package:media_asset_optimizer/media_asset_optimizer.dart';

class DualMediaWidget extends StatelessWidget {
  const DualMediaWidget({super.key, required this.changedAsset});

  final ChangedAsset changedAsset;

  @override
  Widget build(BuildContext context) {
    return Column();
  }
}

class _DualImageWidget extends StatelessWidget {
  const _DualImageWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return const Placeholder();
  }
}

class _DualVideoWidget extends StatelessWidget {
  const _DualVideoWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return const Placeholder();
  }
}

class _DualAudioWidget extends StatelessWidget {
  const _DualAudioWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return const Placeholder();
  }
}
