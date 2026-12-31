~~IMPORTANT!!! Show potential space savings BEFORE running clean or compression~~

1. ~~What if there is discrepancy between assets declared in pubspec.yaml and actual found files/directories.~~
2. ~~Make the main runner more class-like to reduce passing args to every function~~
3. ~~Revamp the printTree, buildTree, displayResults methods.~~
4. ~~Wrap libraries in classes for improved testability~~
5. ~~Display results by Root assets, Android, iOS, macOS, Windows, and Linux sections~~
6. ~~Add getters to assetCleaner and assetCompressor. These are what assetAnalyzer, assetDoctor and others should use to access the cleaner's/compressor's properties~~
7. ~~Add error handling to app.dart~~
8. ~~Add support for passing projectRoot and ignoredDirs in app.dart arguments~~
9. ~~Improve organisation/location of some files/deps~~
10. ~~Consider Move the complex work from app.dart to file_utils~~
11. ~~Add analysis cli mode~~
12. ~~Upgrade image_compression dep. It depends on mime 1.0.0 which is causing issues in some projects~~
13. ~~Define app Exceptions, throw them appropriately and handle them in the application layer (or maybe app.dart)~~
14. ~~Work on video and audio compression layer~~
15. ~~Allow user to choose 'unused' assets to keep (not delete), and 'used' assets to NOT compress~~
16. ~~Ensure the output file format after compression is same as input. Consider adding option for users to allow changing file format or not~~
17. ~~Compression client should use fs, not dart:io directly.~~
18. ~~Compressor should check for unused assets and advice deletion. It does NOT compress unused assets~~
19. ~~Allow users to set compression level~~
20. ~~Add interactive picker for user to select files to NOT clean or NOT compress~~
21. ~~Optimize Android and iOS regex searches. Apply correct regex to correct file types only~~
22. ~~Don't be too quick to delete files. Consider adding used, unused, and indefinite/unclear states. Lean towards keeping unclear/indefinite files~~
23. ~~Move away from interact_cli dependency. Implement our own custom list selector~~

24. ~~Add support for Android, iOS asset folders~~
25. ~~Build the dynamic C libraries for Windows and macOS~~
26. ~~Write tests and setup CI~~
27. ~~Add LICENSE~~
28. 
29. 
30. ~~Add file exceptions~~
31. ~~Test and add/remove more file extensions~~
32. ~~Harden program:~~
 ~~- What if the required inputs are missing, null, or in an invalid format?~~
 ~~- What if the optional inputs are actually absent?~~
 ~~- What happens during asynchronous exceptions?~~
~~- In a sequence of functions where each depends on the last, what happens when a previous one fails?~~
 ~~- Are all possible return types/outputs handled?~~
33. ~~Add lib/src directory~~
34. ~~Wrap all app operations in app.dart in a try catch~~
35. ~~Keep the original media if compression fails (i.e new size is not smaller)~~
36. 
37. ~~Remove dart:io import from app.dart~~
38. ~~Add topics, homepage, repository, issue_tracker to pubspec.yaml~~
39. ~~Test svgs~~
40.
41. 
42. ~~Add all commonly used mobile app asset formats. Some common ones are missing~~
43. ~~Add support for and/or Fix these file formats for ALL transcoders:~~
 ~~- image: png, jpeg, webp, gif, svg~~
 ~~- video: webm, mov~~
 ~~- audio: aac, wav, ogg, mp3~~
45. ~~When run in -a mode, show the default values for quality, output path (something like 'WARNING: This will overwrite these files'), and ffmpeg (if Linux)~~
46. ~~Handle LGPL obligations for LAME~~
47. ~~Remove .fvmrc~~
48. ~~Test dependency compatibility with different projects~~
49. ~~Guard against uninitialized Console()~~
50. ~~Review supported formats on all platforms~~
51. ~~Improve outputs while app is running. They are quite long~~
52. ~~Can't cancel during compression on Windows~~
53. ~~Reorganize new UI code~~
54. ~~Remove test assets and example app~~
55. ~~Create dev branch for contributors. Remove old branches~~
56. ~~Linux: Don't need ffmpeg for images only~~

USER FEEDBACK
1. ~~Modified file hashing/tracking to prevent compressing same files repeatedly on reruns. Also add support for force compress all~~
3. ~~Improve dry-run output~~
4. ~~Store a history of what the tool has done - files modified, size changes~~
5. ~~Update Usage section in README to highlight dry-run, single-file, and output-path first~~.
- ~~Update the changelog file during compression, not after everything is completed~~
2. Show diffs of actual release bundle size before and after running the tool

- ~~Improve test structure. It's highly disorganized~~
- ~~Consider adding an Asset model to clearly differentiate relativePath and absolutePath properties of an asset~~
- ~~Check that tests pass on Windows~~
- ~~Move AssetUtils features into AssetPath~~
- ~~Create example app: Should be a simple app showing a variety of media files - original vs compressed at different qualities~~
- ~~Add tests for ImgTranscoder and CompressionClient.compressImage()~~
- Fix inaccurate pre-compression estimate
- ~~Clean up App().start(). It is doing too much setup work~~
- Add integration test
- Add more fine-grained quality controls per format
- Release audio/video processing as a separate pub.dev package.
- Consider adding demo gif of CLI in action to README
- Add TUI tests
- Add tests that enforce code boundaries: io does not import app, only io imports dart:io (app, model do not), only model (and maybe io) import path 
