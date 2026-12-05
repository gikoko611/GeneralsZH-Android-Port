# Experimental Android ARMv7 port (Redmi 9A target)

This branch adds an isolated 32-bit ARM build configuration. It does **not**
claim that an installable APK is ready yet.

## Target device

- ABI: `armeabi-v7a` (32-bit ARM)
- Android API: 28 minimum; tested target device is Android 10 / API 29
- Renderer: native D3D8-to-OpenGL ES 3.0 (`d3d8gles`)
- Vulkan/DXVK runtime: intentionally not used for the target renderer

The existing Android release is ARM64-only. Changing Gradle's ABI filter alone
would be unsafe: every native dependency in `jniLibs` must be rebuilt for
ARMv7, including SDL3, SDL3_image, OpenAL, FFmpeg and any engine-side shared
libraries. The ARM64 ANGLE prebuilts, DXVK libraries, Vulkan validation layer,
and Adreno-specific driver hooks must not be copied into an ARMv7 APK.

## Configure and compile the engine

The `android-gles-armv7` CMake preset enables the Zero Hour target, statically links `d3d8gles`, and sets `SAGE_ANDROID_GLES_ONLY=ON`. In this mode `cmake/dx8.cmake` supplies DXVK headers to the compatibility layer but skips building DXVK's Vulkan runtime libraries. The standard ARM64 preset and packaging path remain unchanged.

A GitHub Actions workflow is provided at `.github/workflows/android-armv7-gles.yml`; it builds on an Ubuntu x86_64 runner and uploads the engine plus CMake diagnostics. The workflow result, not the existence of the preset, determines whether the source currently compiles.

On a Linux x86_64 build host with Android NDK r26+, a full vcpkg checkout,
CMake 3.25+, Ninja, Meson and pkg-config:

```sh
git submodule update --init references/fbraz3-dxvk
export ANDROID_NDK_HOME="$HOME/Android/Sdk/ndk/<version>"
export VCPKG_ROOT="$HOME/vcpkg"
./scripts/build/android/build-armv7-gles.sh
```

The script verifies that the resulting `libmain.so` is ELF32 / ARM. A successful
engine compile is only the first gate; it does not prove the APK can launch.

## Remaining gates before APK packaging

1. Confirm the engine actually selects and links `d3d8gles` for this preset.
2. Build and audit every runtime JNI library as ELF32 ARM, including SDL3,
   SDL3_image, OpenAL, FFmpeg components and any other `DT_NEEDED` libraries.
3. Make packaging ABI-aware and exclude ARM64-only ANGLE, DXVK, Vulkan and
   Adreno driver artifacts from this GLES build.
4. Confirm the launcher and SDL3 Java glue work on API 29, then assemble and
   inspect the APK's `lib/armeabi-v7a/` contents.
5. Install and test on the Redmi 9A: launcher, game-data selection, main menu,
   skirmish map load, audio, touch gestures, and sustained memory/performance.

## Important limitations

The Redmi 9A has a 32-bit Android userspace and limited RAM/CPU headroom.
Even if the 32-bit engine builds, a full Generals / Zero Hour session may be
slow or memory-constrained. Reduce texture quality and resolution for the
first device test. Game data is not included; use files from a legally owned
copy of the game.
