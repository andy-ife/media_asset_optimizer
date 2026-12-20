import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:test/test.dart';

void main() {
  group('AssetPath', () {
    const projectRoot = '/project';

    AssetPath createAssetPath({
      String absolute = '/project/assets/image.png',
      String relative = '/project/assets/image.png',
    }) {
      return AssetPath(
        absolute: absolute,
        relative: relative,
        projectRoot: projectRoot,
      );
    }

    test('compares paths by normalized absolute and relative values', () {
      final path = createAssetPath(
        absolute: '/project/assets/../assets/image.png',
      );
      final equalPath = createAssetPath();

      expect(path, equals(equalPath));
      expect(path.hashCode, equals(equalPath.hashCode));
    });
  });
}
