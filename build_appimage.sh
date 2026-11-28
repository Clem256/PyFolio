#!/usr/bin/env bash
# Build PyFolio-x86_64.AppImage. Run from the project root:  bash build_appimage.sh
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

# 1. Isolated build environment
python -m venv .venv-build
source .venv-build/bin/activate
pip install -q -r requirements.txt pyinstaller

# 2. Standalone bundle
rm -rf build dist PyFolio.AppDir
pyinstaller --noconfirm --windowed --name PyFolio \
  --add-data "assets/logo.svg:assets" --icon assets/logo.svg run.py

# 3. AppDir
mkdir -p PyFolio.AppDir/usr/bin
cp -r dist/PyFolio/* PyFolio.AppDir/usr/bin/
cp assets/logo.svg PyFolio.AppDir/pyfolio.svg

cat > PyFolio.AppDir/pyfolio.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=PyFolio
Exec=PyFolio %f
Icon=pyfolio
Categories=Office;Viewer;
MimeType=application/pdf;
EOF

cat > PyFolio.AppDir/AppRun <<'EOF'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
exec "$HERE/usr/bin/PyFolio" "$@"
EOF
chmod +x PyFolio.AppDir/AppRun

# 4. Package
TOOL=appimagetool-x86_64.AppImage
if [ ! -x "$TOOL" ]; then
  curl -fL -o "$TOOL" \
    https://github.com/AppImage/appimagetool/releases/download/continuous/$TOOL
  chmod +x "$TOOL"
fi
# --appimage-extract-and-run: works even without FUSE installed
ARCH=x86_64 ./"$TOOL" --appimage-extract-and-run PyFolio.AppDir PyFolio-x86_64.AppImage

echo "Done: $(pwd)/PyFolio-x86_64.AppImage"
