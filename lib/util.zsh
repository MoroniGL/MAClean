# MAClean — utilitários compartilhados
# Tamanhos, confirmação, apagar com segurança, Lixeira e lista de itens escolhíveis.

H="${MACLEAN_HOME:-$HOME}"            # MACLEAN_HOME permite testar numa pasta isolada
CONF_DIR="$H/.config/maclean"
LOG="$H/Library/Logs/maclean.log"
SIMULAR=${SIMULAR:-0}                 # 1 = só mostra o que faria
SIM_TUDO=${SIM_TUDO:-0}               # 1 = responde "todos" sem perguntar (testes/automação)

if [[ -t 1 ]]; then
  B=$'\e[1m' D=$'\e[2m' R=$'\e[31m' G=$'\e[32m' Y=$'\e[33m' C=$'\e[36m' N=$'\e[0m'
else
  B= D= R= G= Y= C= N=
fi

# ─── medidas ────────────────────────────────────────────────────────────────

kb() { du -sk "$@" 2>/dev/null | awk '{s+=$1} END{print s+0}'; }

humano() {
  awk -v k="${1:-0}" 'BEGIN{ b=k*1024;
    if (b>=1e9) s=sprintf("%.1f GB", b/1e9); else if (b>=1e6) s=sprintf("%.0f MB", b/1e6); else s=sprintf("%d KB", k);
    gsub(/\./, ",", s); print s }'
}

# Espaço livre real do contêiner APFS (inclui o que o macOS já pode liberar), em KB
livre_kb() {
  local bytes
  bytes=$(diskutil info / 2>/dev/null | sed -n 's/.*Container Free Space:.*(\([0-9]*\) Bytes).*/\1/p')
  if [[ -n $bytes ]]; then print $(( bytes / 1024 )); else df -k / | awk 'NR==2{print $4}'; fi
}

curto()  { print -r -- "${1/#$H/~}"; }
titulo() { print -r -- ""; print -r -- "${B}${C}$1${N}"; }
aviso()  { print -r -- "  ${Y}!${N} $1"; }
ok()     { print -r -- "  ${G}✓${N} $1"; }
erro()   { print -r -- "${R}✗${N} $1" >&2; exit 1; }
log()    { mkdir -p "${LOG:h}"; print -r -- "$(date '+%F %T') $*" >> "$LOG"; }

confirmar() {
  (( SIM_TUDO )) && return 0
  local r; read -r "r?  $1 [s/N] " </dev/tty || return 1
  [[ $r == [sSyY]* ]]
}

app_aberto() { pgrep -xq "$1" 2>/dev/null; }

# ─── ações seguras ──────────────────────────────────────────────────────────

# Só apaga dentro da pasta do usuário e nunca a própria pasta do usuário.
apagar() {
  local p=$1
  [[ -n $p && $p == $H/* && ${p:A} != ${H:A} ]] || { aviso "recusei apagar $(curto "$p") (fora da sua pasta)"; return 1; }
  [[ -e $p ]] || return 0
  if (( SIMULAR )); then print -r -- "  ${D}[simulação] apagaria $(curto "$p")${N}"; return 0; fi
  rm -rf -- "$p" 2>/dev/null
  log "apagou $p"
  return 0
}

# Manda pra Lixeira pelo Finder (permite "Colocar de volta" e pede senha em apps da App Store).
lixeira() {
  local p=$1
  [[ $p == $H/* || $p == /Applications/* ]] || { aviso "recusei mover $(curto "$p")"; return 1; }
  [[ -e $p ]] || return 0
  if (( SIMULAR )); then print -r -- "  ${D}[simulação] mandaria pra Lixeira: $(curto "$p")${N}"; return 0; fi
  if [[ -z $MACLEAN_HOME ]] && osascript -e "tell application \"Finder\" to delete (POSIX file \"$p\" as alias)" >/dev/null 2>&1; then
    log "lixeira $p"; return 0
  fi
  mkdir -p "$H/.Trash"
  if mv -- "$p" "$H/.Trash/" 2>/dev/null; then log "lixeira $p"; return 0; fi
  aviso "não consegui mover $(curto "$p") — arraste pra Lixeira no Finder"
  return 1
}

# ─── itens escolhíveis ──────────────────────────────────────────────────────
# Cada rodada preenche estas listas; escolher_e_executar mostra e roda o que a pessoa escolher.

typeset -ga I_DESC I_KB I_ACAO I_NOTA

limpar_itens() { I_DESC=(); I_KB=(); I_ACAO=(); I_NOTA=(); }
novo_item()    { I_DESC+=("$1"); I_KB+=("${2:-0}"); I_ACAO+=("$3"); I_NOTA+=("${4:-}"); }

total_itens() { local t=0 k; for k in $I_KB; t=$(( t + k )); print $t; }

mostrar_itens() {
  local i
  for (( i = 1; i <= $#I_DESC; i++ )); do
    printf "  ${B}%2d)${N} %-52s ${G}%9s${N}" $i "${I_DESC[i]}" "$(humano ${I_KB[i]})"
    [[ -n ${I_NOTA[i]} ]] && printf "  ${D}%s${N}" "${I_NOTA[i]}"
    print
  done
  print -r -- "  ${D}Total possível: $(humano $(total_itens))${N}"
}

# Lê "1 3 5", "1-4", "todos" ou vazio (pula). Devolve os números válidos.
escolha_para_numeros() {
  local entrada=$1 max=$2 parte a b n
  local -a nums
  [[ $entrada == (t|todos|tudo|a|all) ]] && { print -r -- ${(j: :)$(seq 1 $max)}; return; }
  for parte in ${=entrada//,/ }; do
    if [[ $parte == <->-<-> ]]; then
      a=${parte%-*} b=${parte#*-}
      for (( n = a; n <= b; n++ )); do (( n >= 1 && n <= max )) && nums+=($n); done
    elif [[ $parte == <-> ]] && (( parte >= 1 && parte <= max )); then
      nums+=($parte)
    fi
  done
  print -r -- ${(u)nums}
}

escolher_e_executar() {
  if (( ! $#I_DESC )); then ok "Nada pra limpar aqui."; return 0; fi
  mostrar_itens
  local r n
  if (( SIM_TUDO )); then r=todos
  else read -r "r?  Quais? (ex.: 1 3, 2-4, 'todos' ou Enter pra pular) " </dev/tty || r=
  fi
  [[ -z $r ]] && { print -r -- "  ${D}Pulado.${N}"; return 0; }
  for n in ${=$(escolha_para_numeros "$r" $#I_DESC)}; do
    print -r -- "  → ${I_DESC[n]}"
    eval "${I_ACAO[n]}"
  done
}
