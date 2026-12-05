#!/bin/zsh
# Testes do MAClean numa pasta pessoal falsa (MACLEAN_HOME). Não toca nos seus arquivos.
# Rodar: zsh tests/maclean_test.zsh

emulate -R zsh
setopt NULL_GLOB
RAIZ="${${0:A}:h:h}"
BIN="$RAIZ/bin/maclean"
FALHAS=0 PASSOU=0

checar() {  # descrição, comando
  if eval "$2"; then PASSOU=$(( PASSOU + 1 )); print -r -- "  ✓ $1"
  else FALHAS=$(( FALHAS + 1 )); print -r -- "  ✗ $1"; fi
}

montar_home() {
  local h=$(mktemp -d /tmp/maclean-teste.XXXXXX)
  mkdir -p "$h/.npm/_cacache" "$h/.npm/_npx" "$h/Library/Developer/Xcode/DerivedData/App" "$h/Downloads"
  mkfile 2m "$h/.npm/_cacache/blob" "$h/.npm/_npx/blob" "$h/Library/Developer/Xcode/DerivedData/App/build"
  mkfile 2m "$h/Downloads/Instalador.pkg"; touch -t 202001010000 "$h/Downloads/Instalador.pkg"

  # projeto com node_modules
  mkdir -p "$h/CC/site/node_modules/react"
  print '{"name":"site"}' > "$h/CC/site/package.json"
  mkfile 2m "$h/CC/site/node_modules/react/index.js"

  # repositório + worktree limpo e enviado
  local repo="$h/CC/app" remoto="$h/remoto.git"
  git init -q --bare "$remoto"
  git init -q "$repo"; git -C "$repo" commit -q --allow-empty -m init
  git -C "$repo" remote add origin "$remoto"; git -C "$repo" push -q -u origin HEAD 2>/dev/null
  git -C "$repo" worktree add -q -b feat "$h/CC/app-feat" 2>/dev/null
  git -C "$h/CC/app-feat" push -q -u origin feat 2>/dev/null
  # worktree com alteração não salva (não pode ser removido)
  git -C "$repo" worktree add -q -b wip "$h/CC/app-wip" 2>/dev/null
  git -C "$h/CC/app-wip" push -q -u origin wip 2>/dev/null
  print "rascunho" > "$h/CC/app-wip/nota.txt"
  print -r -- "$h"
}

export GIT_AUTHOR_NAME=teste GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=teste GIT_COMMITTER_EMAIL=t@t

print "Análise"
H=$(montar_home)
saida=$(MACLEAN_HOME=$H zsh "$BIN" analisar 2>&1)
checar "lista cache do npm"           '[[ $saida == *"Cache do npm"* ]]'
checar "lista DerivedData"            '[[ $saida == *"DerivedData"* ]]'
checar "lista instalador antigo"      '[[ $saida == *"Instalador.pkg"* ]]'
checar "lista node_modules"           '[[ $saida == *"node_modules em ~/CC (1 projetos)"* ]]'
checar "lista worktree limpo"         '[[ $saida == *"Worktree já enviado: app-feat"* ]]'
checar "não lista worktree com rascunho" '[[ $saida != *"app-wip"* ]]'

print "Simulação não apaga nada"
MACLEAN_HOME=$H zsh "$BIN" rodada 1,3 --simular --sim >/dev/null 2>&1
checar "cache do npm continua"        '[[ -d $H/.npm/_cacache ]]'
checar "node_modules continua"        '[[ -d $H/CC/site/node_modules ]]'
checar "worktree continua"            '[[ -d $H/CC/app-feat ]]'

print "Faxina de verdade (rodadas 1 e 3)"
MACLEAN_HOME=$H zsh "$BIN" rodada 1,3 --sim >/dev/null 2>&1
checar "cache do npm apagado"         '[[ ! -d $H/.npm/_cacache ]]'
checar "DerivedData apagado"          '[[ ! -d $H/Library/Developer/Xcode/DerivedData ]]'
checar "instalador foi pra Lixeira"   '[[ -f $H/.Trash/Instalador.pkg ]]'
checar "node_modules apagado"         '[[ ! -d $H/CC/site/node_modules ]]'
checar "código do projeto intacto"    '[[ -f $H/CC/site/package.json ]]'
checar "worktree limpo removido"      '[[ ! -d $H/CC/app-feat ]]'
checar "worktree com rascunho mantido" '[[ -f $H/CC/app-wip/nota.txt ]]'
checar "projeto anotado p/ reinstalar" 'grep -q "$H/CC/site" $H/.config/maclean/reinstalar.txt'
checar "log registrou"                '[[ -s $H/Library/Logs/maclean.log ]]'

print "Reinstalar (simulação)"
saida=$(MACLEAN_HOME=$H zsh "$BIN" reinstalar --simular 2>&1)
checar "reinstalar acha o projeto"    '[[ $saida == *"~/CC/site"* ]]'

print "Segurança"
checar "recusa apagar fora da pasta"  '(MACLEAN_HOME=$H; source $RAIZ/lib/util.zsh; apagar /tmp) | grep -q recusei'
checar "recusa apagar a própria pasta" '(MACLEAN_HOME=$H; source $RAIZ/lib/util.zsh; apagar "$H/") | grep -q recusei'
saida=$(MACLEAN_HOME=$H zsh "$BIN" icloud mover "$H/CC/app" 2>&1)
checar "iCloud recusa projeto de código" '[[ $saida == *"código"* || $saida == *"iCloud Drive não"* ]]'

rm -rf "$H"
print
print "$PASSOU passaram, $FALHAS falharam"
(( FALHAS == 0 ))
