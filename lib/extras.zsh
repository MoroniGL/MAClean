# MAClean — rodada 4 (apps grandes), iCloud, reinstalar e Lixeira

# ─── Rodada 4: apps grandes e dados pesados ─────────────────────────────────

MIN_APP_KB=$(( 500 * 1024 ))   # só mostra apps acima de 500 MB

ultimo_uso() {
  local d
  d=$(mdls -raw -name kMDItemLastUsedDate "$1" 2>/dev/null)
  [[ -z $d || $d == "(null)" ]] && { print -r -- "uso desconhecido"; return; }
  print -r -- "último uso ${d[1,10]}"
}

rodada4_coletar() {
  limpar_itens
  local p k
  local -a linhas
  for p in /Applications/*.app(N/) "$H"/Applications/*(N/); do
    [[ ${p:t} == (MAClean*|Utilities|Utilitários|*.localized) ]] && continue
    k=$(kb "$p")
    (( k >= MIN_APP_KB )) && linhas+=("$k|$p")
  done
  for p in ${(f)"$(print -rl -- $linhas | sort -t'|' -k1,1rn)"}; do
    [[ -z $p ]] && continue
    k=${p%%|*} p=${p#*|}
    novo_item "App: ${${p:t}%.app}" $k "lixeira ${(q)p}" "$(ultimo_uso "$p") — vai pra Lixeira"
  done

  # Dados pesados conhecidos que se recriam ou que valem revisão
  local vm="$H/Library/Application Support/Claude/vm_bundles"
  [[ -d $vm ]] && { k=$(kb "$vm"); (( k > 1048576 )) && novo_item "Claude: máquina virtual do modo agente" $k "apagar ${(q)vm}" "baixada de novo se usar"; }
  local bk="$H/Library/Application Support/MobileSync/Backup"
  [[ -d $bk ]] && { k=$(kb "$bk"); (( k > 1048576 )) && novo_item "Backups antigos do iPhone/iPad" $k "lixeira ${(q)bk}" "confira se tem backup no iCloud antes"; }
}

# ─── iCloud ─────────────────────────────────────────────────────────────────

ICLOUD="$H/Library/Mobile Documents/com~apple~CloudDocs"

tem_codigo() { [[ -n $(find "$1" -maxdepth 3 \( -name .git -o -name node_modules -o -name package.json \) -print -quit 2>/dev/null) ]]; }

cmd_icloud() {
  titulo "☁️  iCloud"
  if [[ ! -d $ICLOUD ]]; then aviso "O iCloud Drive não está ligado neste Mac."; return 0; fi
  if [[ $(defaults read com.apple.finder FXICloudDriveDesktop 2>/dev/null) == 1 ]]; then
    ok "Mesa e Documentos já sincronizam com o iCloud."
  else
    aviso "Mesa e Documentos NÃO estão no iCloud. Ligue em: Ajustes → [seu nome] → iCloud → iCloud Drive."
  fi
  print -r -- "  Ligue também ${B}Otimizar armazenamento do Mac${N} — assim os arquivos ficam só na nuvem e baixam quando você abre."
  print
  print -r -- "  ${B}Candidatos pra mandar pro iCloud${N} ${D}(pastas grandes sem código):${N}"
  local p k achou=0
  for p in "$H"/{Movies,Music,Pictures,Downloads}/*(N) "$H"/*(N/); do
    [[ ${p:t} == (Library|Applications|Public|Desktop|Documents|*.photoslibrary) ]] && continue
    [[ -d $p ]] && tem_codigo "$p" && continue
    k=$(kb "$p"); (( k >= 1048576 )) || continue
    printf "    %-50s %9s\n" "$(curto "$p")" "$(humano $k)"; achou=1
  done
  (( achou )) || print -r -- "    ${D}nenhuma pasta grande encontrada${N}"
  print
  print -r -- "  Pra mover: ${B}maclean icloud mover <pasta>${N}"
  print -r -- "  ${Y}Não coloque projetos de código no iCloud${N} — ele tenta sincronizar node_modules/.git e corrompe repositórios. Pra código, use o GitHub."
}

cmd_icloud_mover() {
  local p=${1:A}
  [[ -e $p ]] || erro "não achei: $1"
  [[ -d $ICLOUD ]] || erro "o iCloud Drive não está ligado"
  [[ $p == $H/* && $p != $ICLOUD* ]] || erro "só movo coisas da sua pasta pessoal"
  [[ -d $p ]] && tem_codigo "$p" && erro "$(curto "$p") parece um projeto de código — use o GitHub, não o iCloud"
  [[ -e $ICLOUD/${p:t} ]] && erro "já existe ${p:t} no iCloud Drive"
  print -r -- "Mover $(curto "$p") ($(humano $(kb "$p"))) pro iCloud Drive?"
  confirmar "Confirmar" || return 0
  if (( SIMULAR )); then print -r -- "  ${D}[simulação] moveria pro iCloud Drive${N}"; return 0; fi
  mv -- "$p" "$ICLOUD/" || erro "falhou ao mover"
  log "icloud $p"
  ok "Movido. O iCloud envia em segundo plano; com 'Otimizar armazenamento' ligado, o espaço local é liberado depois do envio."
}

# ─── reinstalar dependências ────────────────────────────────────────────────

instalar_deps() {
  local d=$1 cmd
  if   [[ -f $d/pnpm-lock.yaml ]]; then cmd=pnpm
  elif [[ -f $d/yarn.lock ]];      then cmd=yarn
  elif [[ -f $d/bun.lockb || -f $d/bun.lock ]]; then cmd=bun
  else cmd=npm
  fi
  command -v $cmd >/dev/null || { aviso "$(curto "$d"): precisa do $cmd instalado"; return 1; }
  print -r -- "  → $(curto "$d") ${D}($cmd install)${N}"
  (( SIMULAR )) && return 0
  ( cd "$d" && $cmd install --silent >/dev/null 2>&1 ) && ok "pronto" || { aviso "falhou — rode '$cmd install' dentro da pasta"; return 1; }
}

cmd_reinstalar() {
  titulo "📦 Reinstalando dependências"
  local -a projs
  if [[ -n $1 ]]; then
    projs=(${(f)"$(find "${1:A}" -maxdepth 4 -name package.json -not -path '*/node_modules/*' 2>/dev/null | xargs -n1 dirname 2>/dev/null)"})
  elif [[ -f $CONF_DIR/reinstalar.txt ]]; then
    projs=(${(f)"$(<"$CONF_DIR/reinstalar.txt")"})
  fi
  local d falhas=0 feitos=0
  for d in $projs; do
    [[ -f $d/package.json && ! -d $d/node_modules ]] || continue
    instalar_deps "$d" && feitos=$(( feitos + 1 )) || falhas=$(( falhas + 1 ))
  done
  (( feitos + falhas )) || { ok "Nada pra reinstalar."; return 0; }
  if (( falhas )); then aviso "$feitos projeto(s) prontos, $falhas com problema"
  else ok "$feitos projeto(s) prontos"; fi
  (( falhas == 0 && ! SIMULAR )) && [[ -z $1 ]] && rm -f "$CONF_DIR/reinstalar.txt"
  return 0
}

# ─── Lixeira ────────────────────────────────────────────────────────────────

cmd_esvaziar_lixeira() {
  confirmar "Esvaziar a Lixeira? Não dá pra desfazer." || return 0
  if (( SIMULAR )); then print -r -- "  ${D}[simulação] esvaziaria a Lixeira${N}"; return 0; fi
  osascript -e 'tell application "Finder" to empty trash' >/dev/null 2>&1 && ok "Lixeira esvaziada." ||
    aviso "não consegui — esvazie pelo Finder (clique direito na Lixeira)"
}
