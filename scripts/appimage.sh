#!/bin/bash
# Package the three Blood executables and first-run sample in a Type 2 AppImage.
set -euo pipefail
cd "$(dirname "$0")/.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
case "$(uname -m)" in
  aarch64) arch=arm64; runtime=aarch64; asset=657373827; digest=9a72a744d221576c9347ec074243acc5c3c7568896b12714e0e82e9f0bf47900 ;;
  x86_64) arch=x64; runtime=x86_64; asset=657374641; digest=617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46 ;;
  *) exit 1 ;;
esac
dest="$PWD/build/Cueframe-0.3.0-linux-$arch.AppImage"
mkdir "$stage/AppDir"
curl -fLsS --retry 3 -H "Accept: application/octet-stream" \
  "https://api.github.com/repos/AppImage/type2-runtime/releases/assets/$asset" -o "$stage/runtime" ||
  curl -fLsS --retry 3 "https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-$runtime" -o "$stage/runtime"
echo "$digest  $stage/runtime" | sha256sum -c -
cp -R assets docs LICENSE build/{cueframe,cueframe-viewer,cueframe-linux,cueframe-panel} "$stage/AppDir/"
cp assets/cueframe.png "$stage/AppDir/"
cat > "$stage/AppDir/AppRun" <<'RUN'
#!/bin/sh
case "${1-}" in
  "") exec "$APPDIR/cueframe-viewer" ;;
  app|preview) shift; exec "$APPDIR/cueframe-viewer" "$@" ;;
  *.scrawl) exec "$APPDIR/cueframe-viewer" "$@" ;;
  *) exec "$APPDIR/cueframe" "$@" ;;
esac
RUN
chmod +x "$stage/AppDir/AppRun"
ln -s cueframe.png "$stage/AppDir/.DirIcon"
cat > "$stage/AppDir/cueframe.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Cueframe
Exec=AppRun %f
Icon=cueframe
Categories=Graphics;AudioVideo;
Terminal=false
DESKTOP
mksquashfs "$stage/AppDir" "$stage/app.squashfs" -all-root -noappend -quiet
cat "$stage/runtime" "$stage/app.squashfs" > "$dest"
chmod +x "$dest"
"$dest" --appimage-extract-and-run --version
"$dest" --appimage-extract-and-run verify assets/Example
