## 1.0.0

- Initial version.

## 1.0.1
- Added the `crypto` package for file hashing.
- Created `media_log.json` to track previously compressed files and skip them on subsequent runs.
- Added the `--force` flag to override the above and compress everything.
- Improved `--dry-run` output.
- Added more dartdocs.
- Bug fixes and improvements.

## 1.0.2
- Added example app
- Content of output directories is now always ignored
- Added readable storage strings to media_log.json
- Improved analysis and media_log.json description

## 1.0.3
- Fixed TUI list overscroll bug
- Fixed dry-run option not working in tutorial
- Lowered example app's sdk version to match the root project's

## 1.0.4
- media_log.json is now updated incrementally after every successful single compression, instead of waiting till the end of the session and then updating in bulk. This means that modified files get tracked even if a session is cancelled/failed halfway.
