# Private fonts

Faces the public repository must not carry. Everything here but this file is ignored by git.

`tools/private-fonts.sh` copies Terminal's face from the Mac's own font folder into this one before a device build.
`PrivateFonts.load` (`lib/design/private_fonts.dart`) loads whatever `.otf` and `.ttf` files it finds here at
startup under one family; with none, Terminal keeps the bundled Red Hat Mono. Never commit a font file here.
