# MAClean — rodadas 1 a 3
# 1) caches de desenvolvimento e lixo seguro
# 2) Docker
# 3) projetos de código (node_modules e worktrees git já enviados)

# ─── Rodada 1: lixo seguro ──────────────────────────────────────────────────

# desc, pasta, [app que precisa estar fechado]
item_cache() {
  local desc=$1 p=$2 app=${3:-} k nota="recriado sozinho"
  [[ -d $p ]] || return 0
  k=$(kb "$p"); (( k > 1024 )) || return 0
  [[ -n $app ]] && nota="feche o $app antes"
  novo_item "$desc" $k "apagar_cache ${(q)p} ${(q)app}" "$nota"
}

apagar_cache() {
  local p=$1 app=$2
  if [[ -n $app ]] && app_aberto "$app"; then
    aviso "$app está aberto — feche e rode de novo pra limpar esse cache"; return 0
  fi
  apagar "$p"
}

acao_simuladores() {
  if (( SIMULAR )); then print -r -- "  ${D}[simulação] apagaria todos os simuladores iOS${N}"; return 0; fi
  xcrun simctl shutdown all >/dev/null 2>&1
  xcrun simctl delete all >/dev/null 2>&1 && log "apagou simuladores iOS"
}

rodada1_coletar() {
  limpar_itens
  local L="$H/Library"
  item_cache "Cache do Google Chrome"               "$L/Caches/Google/Chrome" "Google Chrome"
  item_cache "Cache do Microsoft Edge"              "$L/Caches/Microsoft Edge" "Microsoft Edge"
  item_cache "Xcode: builds temporários (DerivedData)" "$L/Developer/Xcode/DerivedData"
  item_cache "Xcode: arquivos de suporte de iPhones"   "$L/Developer/Xcode/iOS DeviceSupport"
  item_cache "Cache do npm"                         "$H/.npm/_cacache"
  item_cache "Cache do npx"                         "$H/.npm/_npx"
  item_cache "Store do pnpm"                        "$L/pnpm/store"
  item_cache "Cache do Yarn"                        "$L/Caches/Yarn"
  item_cache "Cache do Bun"                         "$H/.bun/install/cache"
  item_cache "Cache do Gradle"                      "$H/.gradle/caches"
  item_cache "Cache do pip"                         "$L/Caches/pip"
  item_cache "Cache do Homebrew"                    "$L/Caches/Homebrew"
  item_cache "Cache do CocoaPods"                   "$L/Caches/CocoaPods"

  local sims="$L/Developer/CoreSimulator/Devices" k
  if [[ -d $sims ]]; then
    k=$(kb "$sims")
    (( k > 10240 )) && novo_item "Simuladores iOS" $k "acao_simuladores" "o Xcode baixa de novo se precisar"
  fi

  # Instaladores (.pkg/.dmg) em Downloads com mais de 2 dias: o app já foi instalado
  local f
  for f in "$H"/Downloads/*.(pkg|dmg)(N.m+2); do
    novo_item "Instalador: ${f:t}" $(kb "$f") "lixeira ${(q)f}" "vai pra Lixeira"
  done
}

# ─── Rodada 2: Docker ───────────────────────────────────────────────────────

docker_dados()  { print -r -- "$H/Library/Containers/com.docker.docker"; }
docker_app()    { print -r -- "/Applications/Docker.app"; }

acao_docker_prune() {
  if (( SIMULAR )); then print -r -- "  ${D}[simulação] rodaria docker system prune -a${N}"; return 0; fi
  docker system prune -a -f --volumes && log "docker system prune"
}

acao_docker_remover() {
  confirmar "Isso apaga TODAS as imagens, containers e volumes do Docker. Continuar?" || { print -r -- "  ${D}Pulado.${N}"; return 0; }
  if (( ! SIMULAR )); then
    osascript -e 'quit app "Docker"' >/dev/null 2>&1
    pkill -f "Docker Desktop" 2>/dev/null
    sleep 2
  fi
  local d=$(docker_dados) item
  # A pasta do contêiner é protegida pelo macOS; apagamos o que tem dentro.
  for item in "$d"/*(DN) ; do apagar "$item"; done
  apagar "$H/Library/Group Containers/group.com.docker"
  apagar "$H/.docker"
  lixeira "$(docker_app)"
  [[ -e /Library/PrivilegedHelperTools/com.docker.vmnetd ]] &&
    aviso "Sobrou um ajudante de sistema do Docker. Pra tirar (pede senha):
      sudo rm /Library/PrivilegedHelperTools/com.docker.vmnetd /Library/LaunchDaemons/com.docker.vmnetd.plist"
  return 0
}

rodada2_coletar() {
  limpar_itens
  local d=$(docker_dados) app=$(docker_app) k ka dias=""
  [[ -d $d || -d $app ]] || return 0
  k=$(kb "$d"); ka=0; [[ -d $app ]] && ka=$(kb "$app")
  (( k + ka > 102400 )) || return 0   # só sobras minúsculas: nada a fazer
  local raw="$d/Data/vms/0/data/Docker.raw"
  [[ -f $raw ]] && dias=$(( ( $(date +%s) - $(stat -f %m "$raw") ) / 86400 ))

  if command -v docker >/dev/null && docker info >/dev/null 2>&1; then
    novo_item "Docker: apagar imagens/containers sem uso" 0 "acao_docker_prune" "mantém o Docker instalado"
  fi
  local nota="apaga imagens e containers"
  [[ -n $dias ]] && nota="sem uso há $dias dias — $nota"
  novo_item "Docker: desinstalar por completo" $(( k + ka )) "acao_docker_remover" "$nota"
}

# ─── Rodada 3: projetos de código ───────────────────────────────────────────

pastas_projetos() {
  local -a lista
  if [[ -n $MACLEAN_PROJETOS ]]; then lista=(${(s.:.)MACLEAN_PROJETOS})
  else lista=("$H/CC" "$H/Projects" "$H/Developer" "$H/code" "$H/dev" "$H/src" "$H/Documents/GitHub")
  fi
  local p; for p in $lista; [[ -d $p ]] && print -r -- "$p"
}

# Worktree git (não o repositório principal) sem alterações e com tudo enviado
worktree_limpo() {
  local d=$1 gitdir
  [[ -f $d/.git ]] || return 1
  gitdir=$(sed -n 's/^gitdir: //p' "$d/.git")
  [[ $gitdir == */worktrees/* ]] || return 1
  [[ -z $(git -C "$d" status --porcelain 2>/dev/null) ]] || return 1
  git -C "$d" rev-parse '@{u}' >/dev/null 2>&1 || return 1
  [[ $(git -C "$d" rev-list --count '@{u}..HEAD' 2>/dev/null) == 0 ]]
}

acao_worktree() {
  local d=$1 comum
  if (( SIMULAR )); then print -r -- "  ${D}[simulação] removeria o worktree $(curto "$d")${N}"; return 0; fi
  comum=$(git -C "$d" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
  git -C "${comum:h}" worktree remove --force "$d" 2>/dev/null && log "removeu worktree $d" ||
    aviso "não consegui remover $(curto "$d")"
}

listar_node_modules() {
  find "$1" -maxdepth 4 -type d -name node_modules -prune 2>/dev/null | grep -v '/node_modules/.*node_modules'
}

acao_node_modules() {
  local base=$1 nm proj
  mkdir -p "$CONF_DIR"
  while IFS= read -r nm; do
    proj=${nm:h}
    (( SIMULAR )) || print -r -- "$proj" >> "$CONF_DIR/reinstalar.txt"
    apagar "$nm"
  done < <(listar_node_modules "$base")
  if (( ! SIMULAR )) && [[ -f $CONF_DIR/reinstalar.txt ]]; then
    sort -u -o "$CONF_DIR/reinstalar.txt" "$CONF_DIR/reinstalar.txt"
  fi
  ok "Quando quiser trabalhar de novo: ${B}maclean reinstalar${N}"
}

rodada3_coletar() {
  limpar_itens
  local base d k qtd
  for base in ${(f)"$(pastas_projetos)"}; do
    for d in "$base"/*(N/) "$base"/*/*(N/); do
      worktree_limpo "$d" || continue
      novo_item "Worktree já enviado: ${d:t}" $(kb "$d") "acao_worktree ${(q)d}" "sem alterações, está no GitHub"
    done
    local -a nms; nms=(${(f)"$(listar_node_modules "$base")"})
    qtd=$#nms
    (( qtd )) || continue
    k=$(kb $nms)
    novo_item "node_modules em $(curto "$base") ($qtd projetos)" $k "acao_node_modules ${(q)base}" "volta com: maclean reinstalar"
  done
}
