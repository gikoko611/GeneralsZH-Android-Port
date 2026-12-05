#!/usr/bin/env bash
# Package the experimental Android ARMv7/GLES engine into an installable APK.
# No proprietary Generals/Zero Hour game archives are bundled.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
BUILD_DIR="${ROOT}/build/android-gles-armv7"
ANDROID_DIR="${ROOT}/android"
ABI="armeabi-v7a"
JNILIBS="${ANDROID_DIR}/app/src/main/jniLibs/${ABI}"
JAVA_SDL="${ANDROID_DIR}/app/src/main/java-sdl"
ASSETS="${ANDROID_DIR}/app/src/main/assets/gamedata"
STAGING="${GX_ANDROID_STAGING:-${HOME}/GeneralsX/android-staging}"

: "${ANDROID_NDK_HOME:?ANDROID_NDK_HOME must point to the installed Android NDK}"
: "${GRADLE_USER_HOME:=${HOME}/.gradle}"

GAME_LIB="${BUILD_DIR}/GeneralsMD/Code/Main/libmain.so"
SDL_JAVA_SRC="${BUILD_DIR}/_deps/sdl3-src/android-project/app/src/main/java/org/libsdl/app"
test -f "${GAME_LIB}" || { echo "ERROR: ARMv7 libmain.so missing; build the engine first."; exit 1; }
test -d "${SDL_JAVA_SRC}" || { echo "ERROR: SDL3 Java glue missing at ${SDL_JAVA_SRC}"; exit 1; }

READELF="$(find "${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt" -name llvm-readelf -type f | head -1)"
test -x "${READELF}" || { echo "ERROR: llvm-readelf not found in NDK"; exit 1; }
HEADER="$("${READELF}" -h "${GAME_LIB}")"
grep -q "ELF32" <<<"${HEADER}" || { echo "ERROR: libmain.so is not ELF32"; exit 1; }
grep -Eq "ARM|ARM EABI" <<<"${HEADER}" || { echo "ERROR: libmain.so is not ARM"; exit 1; }

# Stage every shared object produced by this ARMv7 CMake build. The engine's
# vcpkg dependencies are mostly static; SDL3/OpenAL/GameSpy and any enabled
# shared runtime libraries are copied together, then verified as ELF32 ARM.
rm -rf "${JNILIBS}"
mkdir -p "${JNILIBS}"
while IFS= read -r -d '' lib; do
    name="$(basename "${lib}")"
    if [[ -e "${JNILIBS}/${name}" ]]; then
        if ! cmp -s "${lib}" "${JNILIBS}/${name}"; then
            echo "ERROR: conflicting shared libraries named ${name}"
            exit 1
        fi
    else
        cp "${lib}" "${JNILIBS}/${name}"
    fi
done < <(find "${BUILD_DIR}" -type f -name '*.so' -not -path '*/_deps/*/CMakeFiles/*' -print0)

# SDL3's Java layer must match the SDL3 native library built above.
rm -rf "${JAVA_SDL}"
mkdir -p "${JAVA_SDL}/org/libsdl/app"
cp "${SDL_JAVA_SRC}"/*.java "${JAVA_SDL}/org/libsdl/app/"
PATCH_DIR="${ROOT}/android/patches"
if [[ -d "${PATCH_DIR}" ]]; then
    for patch_file in "${PATCH_DIR}"/*.patch; do
        [[ -f "${patch_file}" ]] || continue
        patch -p1 -d "${JAVA_SDL}" < "${patch_file}"
    done
fi

# Android NDK C++ shared runtime for armeabi-v7a.
LIBCXX="$(find "${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt" -path '*/sysroot/usr/lib/arm-linux-androideabi/libc++_shared.so' -type f | head -1)"
test -n "${LIBCXX}" && test -f "${LIBCXX}" || { echo "ERROR: ARMv7 libc++_shared.so missing"; exit 1; }
cp "${LIBCXX}" "${JNILIBS}/libc++_shared.so"

# Validate every staged library's ABI and report the runtime dependency set.
echo "==> Staged ARMv7 JNI libraries:"
for lib in "${JNILIBS}"/*.so; do
    [[ -f "${lib}" ]] || continue
    hdr="$("${READELF}" -h "${lib}")"
    grep -q "ELF32" <<<"${hdr}" || { echo "ERROR: non-ELF32 library: ${lib}"; exit 1; }
    grep -Eq "ARM|ARM EABI" <<<"${hdr}" || { echo "ERROR: non-ARM library: ${lib}"; exit 1; }
    echo "  $(basename "${lib}")"
done
test -f "${JNILIBS}/libmain.so" || { echo "ERROR: libmain.so not staged"; exit 1; }

# Runtime assets: fonts and DefaultOptions.ini only. The ARMv7 GLES build
# intentionally has no Vulkan/DXVK/AdrenoTools dependency or Turnip payload.
mkdir -p "${ASSETS}"
if [[ ! -f "${STAGING}/fonts/arial.ttf" ]]; then
    GX_FONTS="${STAGING}/fonts" "${ROOT}/scripts/build/ios/stage-fonts.sh"
fi
test -f "${STAGING}/fonts/arial.ttf" || { echo "ERROR: game font assets were not staged"; exit 1; }
rm -rf "${ASSETS}/fonts"
cp -R "${STAGING}/fonts" "${ASSETS}/fonts"
if [[ -f "${STAGING}/DefaultOptions.ini" ]]; then
    cp "${STAGING}/DefaultOptions.ini" "${ASSETS}/DefaultOptions.ini"
else
    cat > "${ASSETS}/DefaultOptions.ini" <<'EOF'
AntiAliasing = 0
DynamicLOD = yes
IdealStaticGameLOD = Medium
StaticGameLOD = Medium
TextureReduction = 1
ShowTrees = yes
UseCloudMap = yes
UseLightMap = yes
EOF
fi
ENGINE_BUILD="$(git -C "${ROOT}" rev-list --count HEAD 2>/dev/null || echo 0)"
mkdir -p "${ANDROID_DIR}/app/src/main/assets"
echo "${ENGINE_BUILD}" > "${ANDROID_DIR}/app/src/main/assets/engine_build.txt"

cd "${ANDROID_DIR}"
gradle --no-daemon :app:assembleDebug -PandroidAbi=armeabi-v7a
APK="${ANDROID_DIR}/app/build/outputs/apk/debug/app-debug.apk"
test -f "${APK}" || { echo "ERROR: APK was not produced"; exit 1; }
APK_ABI="$(unzip -Z1 "${APK}" | grep '^lib/armeabi-v7a/libmain.so$' || true)"
test -n "${APK_ABI}" || { echo "ERROR: APK does not contain armeabi-v7a/libmain.so"; exit 1; }
if unzip -Z1 "${APK}" | grep -q '^lib/arm64-v8a/'; then
    echo "ERROR: APK unexpectedly contains ARM64 native libraries"
    exit 1
fi
echo "==> VERIFIED APK: ${APK}"
sha256sum "${APK}"
