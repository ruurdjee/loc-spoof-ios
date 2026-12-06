#!/usr/bin/env bash
# Downloads the prebuilt idevice xcframework (MIT, https://github.com/jkcoxson/idevice)
# from its GitHub release, verifies the checksum and extracts the iOS device slice
# into Vendor/idevice/{lib,include}.
set -euo pipefail

VERSION="v0.1.68"
SHA256="c9eccdd1942de756d746a2569d93302774ab0eff1cff314ec8118f768b3d8dc7"
URL="https://github.com/jkcoxson/idevice/releases/download/${VERSION}/idevice-xcframework-${VERSION}.zip"
DEST="Vendor/idevice"
SLICE="swift/IDevice.xcframework/ios-arm64"

if [ -f "${DEST}/lib/libidevice_ffi.a" ] && [ -f "${DEST}/include/idevice.h" ] \
   && [ "$(cat "${DEST}/VERSION" 2>/dev/null || true)" = "${VERSION}" ]; then
  echo "idevice ${VERSION} is al aanwezig in ${DEST}"
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

echo "Downloaden: ${URL}"
curl -fsSL --retry 3 -o "${tmp}/idevice.zip" "${URL}"
echo "${SHA256}  ${tmp}/idevice.zip" | shasum -a 256 -c -

unzip -q "${tmp}/idevice.zip" "${SLICE}/*" -d "${tmp}"

rm -rf "${DEST}"
mkdir -p "${DEST}/lib" "${DEST}/include"
cp "${tmp}/${SLICE}/libidevice_ffi.a" "${DEST}/lib/"
cp "${tmp}/${SLICE}/Headers/idevice.h" "${tmp}/${SLICE}/Headers/module.modulemap" "${DEST}/include/"
echo "${VERSION}" > "${DEST}/VERSION"

echo "idevice ${VERSION} klaar in ${DEST}:"
ls -la "${DEST}/lib" "${DEST}/include"
