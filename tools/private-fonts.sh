#!/bin/sh
# Copies Terminal's licensed face (Comic Code Ligatures) from this Mac's font
# folder into assets/private_fonts/, which git ignores, so a device build
# carries it. Without the files it does nothing and the build keeps the
# bundled face. Never commit what it copies.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
dest="$here/assets/private_fonts"
src="$HOME/Library/Fonts"
mkdir -p "$dest"
copied=0
for cut in Regular Medium Bold Italic MediumItalic BoldItalic; do
  file="$src/ComicCodeLigatures-$cut.otf"
  if [ -f "$file" ]; then
    cp "$file" "$dest/"
    copied=$((copied + 1))
  fi
done
echo "private-fonts: $copied of 6 cuts in assets/private_fonts/"
