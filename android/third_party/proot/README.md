# Embedded PRoot runtime

The standalone PRoot executable and loaders in `app/src/main/jniLibs` come from the [DroidNative beta-0.1 F-Droid release](https://github.com/DroidNative/DroidNativeApp/releases/tag/beta-0.1). The release APK's SHA-256 is `5a12b2c44d23df6403bbe93ebe400aae2ef5bc35dd1353557e1e62cdf1d82a66`. Only the PRoot executables for ARM64 and x86-64 are included.

The corresponding sources are included in this directory.

| Component | Source | SHA-256 |
| --- | --- | --- |
| PRoot and loaders | [DroidNative PRoot commit 4ac94ecbb567](https://github.com/DroidNative/proot/tree/4ac94ecbb567608725e1d68d5ea617800a76c9c4) | `c26b74ec32ab134f3e518842f4becc0165e6367a549162139d16a0af91843eb2` |
| talloc 2.5.0 | [Samba talloc source](https://www.samba.org/ftp/talloc/talloc-2.5.0.tar.gz), with the Android sources in `talloc-android/` | `912afa237510ae542a7733998eb18a12bcda35ab6729c8e2ddb43e8d0ebab007` |
| SQLite 3.54.1 | [SQLite amalgamation](https://www.sqlite.org/2026/sqlite-autoconf-3540100.tar.gz) | `926ef8d3eab93fbf6e06011901273eec076b25594a4e1cdadd50c987f4f6d64e` |

See `upstream-build.sh` for the release build configuration. The `build_talloc` and `build_proot` functions compile the included sources with Android NDK 29. Place `talloc-android/` at `native-host/talloc/` when reproducing that layout. PRoot's GPL license is in `COPYING`. The talloc archive includes its LGPL license. SQLite is public domain.
