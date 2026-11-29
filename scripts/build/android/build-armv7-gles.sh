#!/usr/bin/env bash
# Build the Zero Hour engine for Android ARMv7 using the native GLES renderer.
# This deliberately does not build DXVK/Vulkan runtime libraries or package an APK.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
BUILD_DIR="${ROOT}/build/android-gles-armv7"
: "${ANDROID_NDK_HOME:?Set ANDROID_NDK_HOME to an installed Android NDK}"
: "${VCPKG_ROOT:?Set VCPKG_ROOT to a full vcpkg checkout}"
for tool in cmake ninja pkg-config git; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Missing build tool: $tool"; exit 1; }
done
test -f "${ANDROID_NDK_HOME}/build/cmake/android.toolchain.cmake"
test -f "${VCPKG_ROOT}/scripts/buildsystems/vcpkg.cmake"
test -d "${ROOT}/references/fbraz3-dxvk/include/native/windows" && test -d "${ROOT}/references/fbraz3-dxvk/include/native/directx" || {
  echo "Missing DXVK headers submodule. Run: git submodule update --init references/fbraz3-dxvk"; exit 1;
}
cd "${ROOT}"
echo "==> Configure ARMv7 / GLES preset"
cmake --preset android-gles-armv7
echo "==> Build Zero Hour engine with statically linked GLES backend"
cmake --build "${BUILD_DIR}" --target z_generals -j"${GX_BUILD_JOBS:-2}"
READELF="${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-readelf"
if [[ ! -x "$READELF" ]]; then READELF="$(find "${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt" -name llvm-readelf -type f | head -1)"; fi
GAME_LIB="$(find "${BUILD_DIR}" -name libmain.so -not -path "*/_deps/*" | head -1)"
test -n "$GAME_LIB" || { echo "ERROR: libmain.so was not produced"; exit 1; }
HEADER="$("$READELF" -h "$GAME_LIB")"
grep -q "ELF32" <<<"$HEADER" || { echo "ERROR: output is not ELF32"; exit 1; }
grep -Eq "ARM|ARM EABI" <<<"$HEADER" || { echo "ERROR: output is not ARMv7"; exit 1; }
echo "==> ARMv7 engine build verified: $GAME_LIB"
echo "NOTE: Engine ABI verified. APK packaging remains disabled until all JNI dependencies are staged as ARMv7."
