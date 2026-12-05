#!/bin/zsh
# Instala o MAClean: copia pra ~/.local/share/maclean e cria o comando ~/.local/bin/maclean
emulate -R zsh
ORIGEM="${0:A:h}"
DESTINO="$HOME/.local/share/maclean"
BIN="$HOME/.local/bin"

mkdir -p "$DESTINO" "$BIN"
rm -rf "$DESTINO/lib" "$DESTINO/bin"
cp -R "$ORIGEM/lib" "$ORIGEM/bin" "$DESTINO/"
chmod +x "$DESTINO/bin/maclean"
ln -sf "$DESTINO/bin/maclean" "$BIN/maclean"

print "✓ MAClean instalado. Rode: maclean"
if [[ ":$PATH:" != *":$BIN:"* ]]; then
  print "  Adicione ao PATH (uma vez só):"
  print "    echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc && source ~/.zshrc"
fi
