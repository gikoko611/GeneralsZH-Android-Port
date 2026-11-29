# Android 32-bit ARMv7 (armeabi-v7a) overlay triplet.
# Keep the API level aligned with the Android CMake preset.
# Requires ANDROID_NDK_HOME to point at an installed Android NDK.
set(VCPKG_TARGET_ARCHITECTURE arm)
set(VCPKG_CRT_LINKAGE dynamic)
set(VCPKG_LIBRARY_LINKAGE static)
set(VCPKG_CMAKE_SYSTEM_NAME Android)
set(VCPKG_MAKE_BUILD_TRIPLET "--host=arm-linux-androideabi")
set(VCPKG_CMAKE_CONFIGURE_OPTIONS -DANDROID_ABI=armeabi-v7a -DANDROID_PLATFORM=android-28 -DANDROID_STL=c++_shared)
