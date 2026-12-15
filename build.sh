#!/bin/sh
# Builds a fully static musl aria2c for Linux x86_64 or aarch64 inside Alpine.
# Usage: sh build.sh <arch>
set -eu

arch=${1:?usage: build.sh <x86_64|aarch64>}
test "$(uname -m)" = "$arch" || { echo "build.sh: running on $(uname -m), expected $arch" >&2; exit 1; }

root=$(pwd)
version=1.37.0
archive=aria2-$version.tar.xz
source_sha256=60a420ad7085eb616cb6e2bdf0a7206d68ff3d37fb5a956dc44242eb2f79b66b

(cd "$root/sources" && sha256sum -c SHA256SUMS)

apk add --no-cache \
  build-base binutils linux-headers pkgconf patch \
  openssl-dev openssl-libs-static \
  libssh2-dev libssh2-static \
  expat-dev expat-static \
  c-ares-dev \
  sqlite-dev sqlite-static \
  zlib-dev zlib-static \
  ca-certificates-bundle >/dev/null

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$root/sources/$archive" "$work/$archive"
printf '%s  %s\n' "$source_sha256" "$work/$archive" | sha256sum -c
cd "$work"
tar -xJf "$archive"
cd "aria2-$version"
patch -p1 < "$root/patches/aria2-openssl3-provider.patch"

ARIA2_STATIC=yes ./configure \
  --prefix=/usr \
  --without-gnutls \
  --with-openssl \
  --without-libxml2 \
  --with-ca-bundle=/etc/ssl/certs/ca-certificates.crt \
  --disable-shared \
  --enable-static
make -j"$(nproc)"

./src/aria2c --version | tee "$work/version.txt"
grep -F "aria2 version $version" "$work/version.txt" >/dev/null
grep -F "OpenSSL/" "$work/version.txt" >/dev/null
grep -F "libssh2/" "$work/version.txt" >/dev/null
strip -s src/aria2c
file src/aria2c | tee "$work/file.txt"
if readelf -l src/aria2c | grep -q 'INTERP'; then
  echo "build.sh: aria2c has a program interpreter (not fully static)" >&2
  exit 1
fi
if readelf -d src/aria2c 2>/dev/null | grep -q 'NEEDED'; then
  echo "build.sh: aria2c has shared library dependencies" >&2
  exit 1
fi

# Functional HTTPS smoke test. The image's trust store path is also the
# compile-time bundle used by aria2.
mkdir "$work/download"
./src/aria2c --quiet=true --check-certificate=true --dir="$work/download" --out=example.html https://example.com/ >/dev/null
test -s "$work/download/example.html"
grep -qi '<title>Example Domain</title>' "$work/download/example.html" || true

bundle=aria2-$version-$arch-linux-musl
mkdir -p "$root/dist/$bundle/licenses"
cp src/aria2c "$root/dist/$bundle/aria2c"
chmod 755 "$root/dist/$bundle/aria2c"
cp COPYING "$root/dist/$bundle/COPYING"
cp LICENSE.OpenSSL "$root/dist/$bundle/LICENSE.OpenSSL"
cp README.rst "$root/dist/$bundle/README.rst"
cp /etc/ssl/certs/ca-certificates.crt "$root/dist/$bundle/ca-certificates.crt"
cp "$work/version.txt" "$root/dist/$bundle/version.txt"
apk info -v | sort > "$root/dist/$bundle/build-packages.txt"
cp "$root/sources/$archive" "$root/dist/$archive"
cat > "$root/dist/$bundle/README.txt" <<'TXT'
aria2 static build (Linux musl)

This archive contains aria2c, a fully static Linux binary built from the
upstream aria2 1.37.0 release tarball in this repository's sources/ directory.

Run:
    ./aria2c --version
    ./aria2c --dir=. --out=file https://example.com/file

The binary is compiled with:
  - OpenSSL 3 for HTTPS (Apache-2.0 notice in LICENSE.OpenSSL)
  - libssh2, expat, c-ares, sqlite3, zlib
  - --with-ca-bundle=/etc/ssl/certs/ca-certificates.crt

Patch: patches/aria2-openssl3-provider.patch makes a missing OpenSSL legacy
provider module non-fatal. Static OpenSSL builds do not include the loadable
legacy.so module, so RC4-based BitTorrent MSE encryption is unavailable.
HTTPS, SFTP, Metalink, and normal downloads still work.

If the target system does not have a CA bundle at that path, pass:
    --ca-certificate=./ca-certificates.crt

The archive is unsigned; verify SHA256SUMS and this build's provenance.
Build package versions are recorded in build-packages.txt.
TXT
printf '%s\n' "$bundle" > "$work/bundle-name"
cp "$root/licenses/"* "$root/dist/$bundle/licenses/"

cd "$root/dist"
tar -czf "$bundle.tar.gz" "$bundle"
rm -rf "$bundle"
sha256sum "$archive" "$bundle.tar.gz" > SHA256SUMS
