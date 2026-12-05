#!/usr/bin/env bash
# Package the experimental ARMv7/GLES Zero Hour engine as an installable APK.
# This intentionally does not stage DXVK, Vulkan drivers, or ARM64 libraries.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
BUILD_DIR="${ROOT}/build/android-gles-armv7"
ANDROID_DIR="${ROOT}/android"
ABI_DIR="${ANDROID_DIR}/app/src/main/jniLibs/armeabi-v7a"
JAVA_SDL="${ANDROID_DIR}/app/src/main/java-sdl"
ASSETS="${ANDROID_DIR}/app/src/main/assets"
GAMEDATA="${ASSETS}/gamedata"
STAGING="${GX_ANDROID_STAGING:-${HOME}/GeneralsX/android-staging}"
: "${ANDROID_NDK_HOME:?ANDROID_NDK_HOME is required}"

READELF="${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf"
if [[ ! -x "${READELF}" ]]; then
  READELF="$(find "${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt" -name llvm-readelf -type f | head -1)"
fi
[[ -x "${READELF}" ]] || { echo "ERROR: llvm-readelf not found"; exit 1; }

GAME_LIB="${BUILD_DIR}/GeneralsMD/Code/Main/libmain.so"
[[ -f "${GAME_LIB}" ]] || { echo "ERROR: ARMv7 libmain.so missing: ${GAME_LIB}"; exit 1; }

echo "==> Stage ARMv7 native libraries"
rm -rf "${ABI_DIR}"
mkdir -p "${ABI_DIR}"
cp "${GAME_LIB}" "${ABI_DIR}/libmain.so"

# Copy only Android ELF32/ARM shared objects from the CMake build tree.
# This captures SDL3 and the exact shared dependencies selected by the GLES build,
# while filtering out host tools and any accidentally built ARM64 libraries.
while IFS= read -r -d '' src; do
  [[ "${src}" == "${GAME_LIB}" ]] && continue
  header="$("${READELF}" -h "${src}" 2>/dev/null || true)"
  grep -q 'Class:.*ELF32' <<<"${header}" || continue
  grep -Eq 'Machine:.*ARM' <<<"${header}" || continue
  name="$(basename "${src}")"
  if [[ -e "${ABI_DIR}/${name}" ]]; then
    if ! cmp -s "${src}" "${ABI_DIR}/${name}"; then
      echo "ERROR: conflicting ARMv7 libraries share the name ${name}: ${src}"
      exit 1
    fi
  else
    cp "${src}" "${ABI_DIR}/${name}"
  fi
done < <(find "${BUILD_DIR}" -type f -name '*.so' -print0)

# Android NDK's shared C++ runtime is required by the C++ engine.
LIBCXX="$(find "${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt" -path '*/sysroot/usr/lib/arm-linux-androideabi/libc++_shared.so' -type f | head -1)"
[[ -n "${LIBCXX}" && -f "${LIBCXX}" ]] || { echo "ERROR: ARMv7 libc++_shared.so missing from NDK"; exit 1; }
cp "${LIBCXX}" "${ABI_DIR}/libc++_shared.so"

# Verify every staged library is ELF32 ARM and the mandatory SDL/game libraries exist.
for lib in "${ABI_DIR}"/*.so; do
  header="$("${READELF}" -h "${lib}")"
  grep -q 'Class:.*ELF32' <<<"${header}" || { echo "ERROR: not ELF32: ${lib}"; exit 1; }
  grep -Eq 'Machine:.*ARM' <<<"${header}" || { echo "ERROR: not ARM: ${lib}"; exit 1; }
done
[[ -f "${ABI_DIR}/libSDL3.so" ]] || { echo "ERROR: libSDL3.so not staged"; exit 1; }
echo "==> Staged native libraries:"
ls -lh "${ABI_DIR}"

# Stage the SDL Java glue from the same SDL source tree used by the native build.
SDL_JAVA="${BUILD_DIR}/_deps/sdl3-src/android-project/app/src/main/java/org/libsdl/app"
[[ -d "${SDL_JAVA}" ]] || { echo "ERROR: SDL3 Java glue not found: ${SDL_JAVA}"; exit 1; }
rm -rf "${JAVA_SDL}"
mkdir -p "${JAVA_SDL}/org/libsdl/app"
cp "${SDL_JAVA}"/*.java "${JAVA_SDL}/org/libsdl/app/"
PATCH_DIR="${ROOT}/android/patches"
if [[ -d "${PATCH_DIR}" ]]; then
  for patch_file in "${PATCH_DIR}"/*.patch; do
    [[ -f "${patch_file}" ]] || continue
    patch -p1 -d "${JAVA_SDL}" < "${patch_file}"
  done
fi

# Stage small, redistributable runtime assets only. The user's proprietary game
# archives are never bundled in this APK.
mkdir -p "${GAMEDATA}"
if [[ ! -f "${STAGING}/fonts/arial.ttf" ]]; then
  GX_FONTS="${STAGING}/fonts" "${ROOT}/scripts/build/ios/stage-fonts.sh"
fi
rm -rf "${GAMEDATA}/fonts"
cp -R "${STAGING}/fonts" "${GAMEDATA}/fonts"
cat > "${GAMEDATA}/DefaultOptions.ini" <<'EOF'
AntiAliasing = 0
BuildingOcclusion = yes
DynamicLOD = no
ExtraAnimations = yes
IdealStaticGameLOD = Medium
Retaliation = yes
ShowSoftWaterEdge = yes
ShowTrees = yes
StaticGameLOD = Medium
TextureReduction = 1
UseAlternateMouse = no
UseCloudMap = yes
UseDoubleClickAttackMove = no
UseLightMap = yes
UseShadowDecals = yes
UseShadowVolumes = yes
EOF
# The GLES renderer does not consume DXVK configuration or a Vulkan driver bundle.
rm -f "${GAMEDATA}/dxvk.conf"
rm -rf "${ASSETS}/default_driver"
mkdir -p "${ASSETS}/default_driver"
ENGINE_BUILD="$(git -C "${ROOT}" rev-list --count HEAD 2>/dev/null || echo 0)"
printf '%s\n' "${ENGINE_BUILD}" > "${ASSETS}/engine_build.txt"

echo "==> Build ARMv7 APK"
cd "${ANDROID_DIR}"
gradle --no-daemon -PandroidAbi=armeabi-v7a assembleDebug
APK="${ANDROID_DIR}/app/build/outputs/apk/debug/app-debug.apk"
[[ -f "${APK}" ]] || { echo "ERROR: APK not produced"; exit 1; }

# Fail the workflow if Gradle packaged an ABI other than the intended 32-bit ARM.
unzip -l "${APK}" | grep -q 'lib/armeabi-v7a/libmain.so' || { echo "ERROR: ARMv7 libmain.so missing from APK"; exit 1; }
unzip -l "${APK}" | grep -q 'lib/armeabi-v7a/libSDL3.so' || { echo "ERROR: ARMv7 SDL3 missing from APK"; exit 1; }
echo "==> APK ready: ${APK}"
ls -lh "${APK}"
