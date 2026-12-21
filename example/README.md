### example

The assets/ folder has two subfolders: original/ and compressed/. compressed/ contains the compressed versions of the files in original/.

When run, the sample app displays a side-by-side comparison of matching assets from these folders to show the difference in quality. The assets should have matching names in both folders e.g assets/original/logo.png and assets/compressed/logo.png.

You can play around with these files and use media_asset_optimizer to try different quality settings. Remember to specify the output folder as `assets/compressed`. For example:

```sh
dart run media_asset_optimizer -o assets/compressed -a -q 60  # Try different -q (--quality) values 
```
