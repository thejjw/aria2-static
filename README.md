# aria2 static builds

GitHub Actions builds the upstream [aria2 1.37.0](https://github.com/aria2/aria2/releases/tag/release-1.37.0)
source for Linux x86-64 and ARM64 with musl and OpenSSL 3. The workflow uploads
archives and SHA-256 manifests for verification and publishes them on `v*` tags.

The build uses the pinned upstream source tarball in `sources/` and Alpine 3.24
static libraries (OpenSSL 3.5.x, libssh2, expat, c-ares, SQLite, zlib). A minimal
patch, `patches/aria2-openssl3-provider.patch`, makes a missing OpenSSL legacy
provider non-fatal: static OpenSSL builds do not include the loadable `legacy.so`
module, so RC4-based BitTorrent MSE encryption is unavailable, while HTTPS, SFTP,
Metalink, and normal downloads remain enabled.

GitHub Releases carry the binary archives, `SHA256SUMS`, and the original upstream
source tarball. Each archive includes `aria2c`, the `ca-certificates.crt` bundle,
licenses, `build-packages.txt`, and version/build notes.

## Build locally

Inside an Alpine 3.24 container:

```sh
sh build.sh x86_64
```

The build verifies `sources/SHA256SUMS`, configures with
`ARIA2_STATIC=yes --without-gnutls --with-openssl --without-libxml2
--with-ca-bundle=/etc/ssl/certs/ca-certificates.crt`, checks that the result has
no dynamic interpreter or `NEEDED` entries, and runs an HTTPS smoke test before
packaging. Dist output is written to `dist/`.
