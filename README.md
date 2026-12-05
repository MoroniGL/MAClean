# MAClean

Libera espaço no Mac em 4 rodadas — você vê quanto cada coisa ocupa e escolhe item por item o que sai. Feito pra quem programa e vive com o disco cheio de caches, Docker, `node_modules` e apps esquecidos.

## Instalar

```bash
git clone https://github.com/MoroniGL/MAClean.git
cd MAClean && ./install.sh
```

## Usar

```bash
maclean analisar      # só mostra o que dá pra liberar, não apaga nada
maclean               # faxina guiada, rodada por rodada
maclean --simular     # ensaio: mostra o que faria
```

| Rodada | O quê | Risco |
|---|---|---|
| 1 · Lixo seguro | Caches do Chrome, npm, npx, pnpm, Yarn, Bun, Gradle, pip, Homebrew, Xcode DerivedData, simuladores iOS, instaladores `.pkg`/`.dmg` esquecidos | Nenhum — tudo se recria |
| 2 · Docker | Limpar imagens sem uso ou desinstalar por completo (mostra há quantos dias não é usado) | Apaga imagens/containers |
| 3 · Projetos | `node_modules` (volta com `maclean reinstalar`) e worktrees git sem alterações e já enviados | Nenhum código se perde |
| 4 · Apps | Apps acima de 500 MB com data do último uso, VM do Claude, backups antigos do iPhone | Vai pra Lixeira |

Outros comandos:

```bash
maclean rodada 1,3            # só algumas rodadas
maclean reinstalar            # reinstala os node_modules apagados (npm/pnpm/yarn/bun)
maclean icloud                # o que dá pra mandar pro iCloud (e o que NÃO mandar)
maclean icloud mover ~/Videos
maclean esvaziar-lixeira
```

## Segurança

- Nada é apagado sem você escolher.
- Só apaga dentro da sua pasta pessoal; apps vão pra Lixeira pelo Finder (dá pra "Colocar de volta").
- Worktrees com alterações não salvas ou commits não enviados nunca aparecem.
- O iCloud recusa pastas com código (`.git`, `node_modules`, `package.json`).
- Tudo fica registrado em `~/Library/Logs/maclean.log`.

## Testes

```bash
zsh tests/maclean_test.zsh
```

Rodam numa pasta pessoal falsa (`MACLEAN_HOME`), sem tocar nos seus arquivos.

Licença MIT.
