<div align="center">

<img src="assets/banner.svg" alt="KALI SETUP" width="780">

**`// weaponize a clean Kali in one shot - keep every box in sync`**

[![Bash](https://img.shields.io/badge/shell-bash%20%7C%20zsh-121011?style=for-the-badge&logo=gnubash&logoColor=00ff41)](#)
[![Kali](https://img.shields.io/badge/Kali-rolling-367BF0?style=for-the-badge&logo=kalilinux&logoColor=white)](#)
[![Platform](https://img.shields.io/badge/platform-linux-00ff41?style=for-the-badge&logo=linux&logoColor=black)](#)
[![lint](https://github.com/SysK69/Kali-Setup/actions/workflows/shellcheck.yml/badge.svg)](https://github.com/SysK69/Kali-Setup/actions/workflows/shellcheck.yml)
[![e2e: fresh Kali](https://github.com/SysK69/Kali-Setup/actions/workflows/e2e.yml/badge.svg)](https://github.com/SysK69/Kali-Setup/actions/workflows/e2e.yml)

[🇬🇧 English](README.md) · **🇮🇹 Italiano**

🌐 **[Sito live](https://sysk69.github.io/Kali-Setup/it/)**

</div>

---

## `> COS'È`

**kali-setup** automatizza la configurazione e la manutenzione di una Kali da pentest. Invece di configurare ogni macchina a mano - e di ricordarti cosa hai installato, dove e con quale package manager - **lo dichiari una volta** in questo repo (liste di tool + script).

Poi su qualsiasi Kali: cloni, lanci un comando, e ottieni lo **stesso identico ambiente** - pulito, con tutti i tool aggiornati. Quando aggiungi o cambi qualcosa, basta un `git pull` e **tutte le tue Kali si allineano**.

Addio PATH inquinato dai venv, impacket installato in tre modi diversi, e binari in `/opt` scaricati mesi fa e mai aggiornati.

```console
root@kali:~# git clone https://github.com/SysK69/Kali-Setup kali-setup
root@kali:~# cd kali-setup && ./setup.sh
root@kali:~# source ~/.zshrc
root@kali:~# update-all        # keep it fresh, forever
```

---

## `> COME FUNZIONA`

| | componente | fa cosa | quando |
|---|-----------|---------|--------|
| 🧹 | **`setup.sh`** | bonifica + configura una Kali (PATH, duplicati, impacket, tool) | una volta, su macchina nuova |
| 🔄 | **`update-all`** | aggiorna *tutto* (sistema + tool + repo stesso) in un comando | settimanale / pre-engagement |
| 📦 | **`tools-sync`** | gestisce `/opt/pentest-tools` da manifesti dichiarativi | dentro update-all, o a mano |

**Principi**

- **Dichiarativo** - descrivi *cosa* vuoi (liste), non i passi per installarlo
- **Idempotente** - rilanciabile in sicurezza; ogni step fa solo ciò che manca
- **Single source of truth** - un posto per ogni cosa, niente copie che divergono
- **Multi-host** - il repo è la verità condivisa; ogni macchina si allinea con `git pull`
- **Rimuove solo ciò che è dichiarato** - i tool obsoleti e i doppioni indicati nei manifesti vengono tolti in automatico; ciò che non è dichiarato viene solo segnalato, e la pulizia di `/opt/pentest-tools` chiede sempre conferma

<details>
<summary>step di <code>setup.sh</code></summary>

```diff
+ [0] PREREQS    installa i mancanti tra git · curl · python3 · pipx · zsh
+ [1] AUDIT      PATH, pipx, apt pentest tools
+ [2] FIX PATH   rimuove venv · ~/.local/bin davanti a /usr/bin
- [3] PURGE      crackmapexec · dirbuster · zenmap · wfuzz
- [4] IMPACKET   pulisce gli script impacket reali (non pipx) da ~/.local/bin
+ [5] TOOLS      apt.list + pipx.list · fuori i tool pipx obsoleti/doppioni
+ [6] /opt       crea /opt/pentest-tools · tool git + release · scaffold liste locali
+ [7] ARM        collega update-all a ~/.zshrc
+ [8] CHECK      stato finale: python3, impacket, tool pipx, PATH
```
Ogni step è guardato e salta ciò che è già a posto. Rilanciabile senza danni.
</details>

---

## `> update-all()`

Un comando, aggiorna tutto - e aggiorna sé stesso (step 1 = `git pull` di questo repo).

| # | target | cosa |
|---|--------|------|
| `1` | **kali-setup** | `git pull` del repo → auto-sync multi-host · riallineamento automatico se la storia è stata riscritta |
| `2` | **tools-sync** | `/opt/pentest-tools` dai manifesti |
| `3` | **apt** | full-upgrade · recupera i "kept-back" · `autoremove --purge` vecchi kernel · `apt clean` · journal limitato a 200 MB · servizi riavviati senza domande · avviso reboot |
| `4` | **pipx** | tool Python da `tools/pipx.list` (impacket dev, dploot, git-dumper): fuori obsoleti/doppioni, dentro i mancanti, poi upgrade |
| `5` | **npm** | tool Node.js globali (da `npm.list` locale) |
| `6` | **pip --user** | librerie Python (da `pip.list` locale) |
| `7` | **/opt** | cloni git manuali in `/opt/pentest-tools/` |

**Da sapere**

- **Fonte unica:** la funzione sta in [`shell/update-all.zsh`](shell/update-all.zsh), sorgiata da `~/.zshrc`. Le modifiche sono attive dalla **shell successiva** (o dopo `source ~/.zshrc`).
- **Password una volta sola:** `update-all` chiede sudo subito all'avvio e lo mantiene valido per tutto il run, così non si ferma mai a metà in attesa della password.
- **Summary:** alla fine di ogni run stampa l'esito per-step (ok / warn / skip).
- **Sottoinsieme:** `update-all --only apt,npm` esegue solo quegli step.
- **Anteprima:** `update-all --dry-run` mostra cosa *farebbe* l'upgrade, senza toccare nulla.
- **Check release:** lo step apt segnala una nuova release Kali quando esce.
- **Controllo PostgreSQL:** dopo un aggiornamento di glibc, i database con collation non aggiornata compaiono nel riepilogo insieme alla correzione (nulla viene modificato in automatico).
- **Riavvio:** quando un nuovo kernel o librerie aggiornate lo richiedono, il riepilogo finisce con `⚠ REBOOT Kali to finish the update`. `update-all` non riavvia mai da solo.
- Aiuto completo: `update-all --help`.

**Disinstallazione** - `./uninstall.sh` scollega `update-all` da `~/.zshrc` e rimuove i symlink dei tool (aggiungi `--purge` per cancellare anche `/opt/pentest-tools` e la config locale). Il `~/.zshrc` viene backuppato prima. **Non** annulla le modifiche one-off di sistema (purge apt, impacket).

---

## `> TOOL MANAGER` - `/opt/pentest-tools/`

I tool esterni (non da apt) stanno in `/opt/pentest-tools/`. Li elenchi in un **manifesto** - un file di testo, un tool per riga - e `tools-sync.sh` li installa e aggiorna, identici su ogni Kali.

```bash
bin/tools-sync.sh                 # sync completo (git + release · condivisi + locali)
bin/tools-sync.sh --git-only      # solo repo git
bin/tools-sync.sh --release-only  # solo binari da GitHub Releases
bin/tools-sync.sh --import        # suggerisce tool trovati (non sposta nulla)
bin/tools-sync.sh --dedup         # copie sparse → keep/backup/trash/delete (chiede)
bin/tools-sync.sh --prune         # rimuove tool non dichiarati (opt-in, chiede)
```

| manifesto | formato | aggiornamento |
|-----------|---------|---------------|
| `tools/git.list` | `nome \| url_git` | `git clone` → poi `git pull` |
| `tools/release.list` | `nome \| owner/repo \| glob [\| sha_glob]` - `{arch}` nel glob = questa CPU | ultima release GitHub (solo se il tag cambia) |

- Tool **condivisi** in `tools/*.list` (committati) → si propagano su tutte le macchine a `update-all`.
- Voci **locali / per-macchina** in `~/.config/kali-setup/local.*.list` → fuori dal git.
- I binari release linux ottengono un symlink stabile `~/.local/bin/<nome>` → esegui `chisel`, non `chisel_1.12.0_linux_amd64`.
- `--dedup` trova vecchie copie sparse di un tool (per remote git o nome), mostra ogni versione accanto a quella canonica, e chiede (menu numerato) **keep / backup / trash / delete** - senza mai toccare `/opt/pentest-tools`.
- **Integrità:** ogni binario release è verificato contro il checksum **SHA256** pubblicato nella release (non corrisponde → non installato). Rigoroso di default: un tool senza checksum pubblicato viene **saltato**, a meno che la sua riga nel manifesto finisca con `| none` (es. linpeas/winpeas) → installato con avviso `UNVERIFIED`. `KALI_SETUP_STRICT_SHA=0` allenta il controllo per tutti i tool. Lo SHA256 prova che il file è quello pubblicato nella release - **non** è una firma GPG.

---

## `> MULTI-HOST SYNC` - *strategia B*

```
   KALI #1 ──git push──▶ github.com/SysK69/Kali-Setup
                                  │
                   update-all → git pull
          ┌──────────────┬───────┴───────┐
          ▼              ▼                ▼
       KALI #2        KALI #3    ...   KALI #n
```

Modifichi config/manifesti su una macchina → push → ogni altra Kali li riceve al prossimo `update-all`. Config condivisa nel repo; eccezioni locali in `~/.config/kali-setup/`.

### Fallo tuo

I manifesti in `tools/` sono il **mio** set di tool - un esempio funzionante, non una lista fissa. Per usare il tuo:

1. Fai un **fork** di questo repo e clona il tuo fork su ogni Kali.
2. Modifica i manifesti condivisi:

   | file | cosa | regola |
   |------|------|--------|
   | `tools/apt.list` | tool dai repo Kali | **scelta predefinita** - Kali li pacchettizza, testa e aggiorna |
   | `tools/pipx.list` | tool Python via pipx | solo se Kali non ha il tool o ne ha una versione chiaramente vecchia - scrivi il motivo; `-nome` segna un tool obsoleto da rimuovere |
   | `tools/git.list` · `tools/release.list` | `/opt/pentest-tools` (clone git, binari release) | non pacchettizzati altrove |

3. Commit + push → ogni macchina che lancia `update-all` segue il tuo fork.

**Un tool, una fonte:** la copia pipx o gem di un pacchetto presente in `apt.list` viene rimossa (nessuno step `gem`: i tool Ruby di Kali arrivano da apt), i tool pipx obsoleti vengono rimossi, e i pacchetti pipx non dichiarati da nessuna parte vengono **elencati, mai cancellati** - tienili in `local.pipx.list` o disinstallali. Un'eccezione voluta: `python3-impacket` di Kali resta come libreria per altri tool Kali, mentre pipx fornisce gli script impacket più recenti.

---

## `> REQUIREMENTS`

- **Shell: solo `zsh`** (default Kali). `setup.sh` scrive solo in `~/.zshrc`; `update-all.zsh` usa sintassi zsh/bash, non POSIX `sh`.
- Serve inoltre: `git`, `curl`, `python3`, `pipx` - `setup.sh` installa quelli mancanti (Kali minimale, container, immagini cloud). `gh` opzionale (rate-limit GitHub alto / repo private).
- **Testato su una Kali pulita:** la CI installa tutto su un container `kalilinux/kali-rolling` vergine (`setup.sh` due volte + `update-all`) a ogni push e **ogni settimana**, perché Kali è rolling. Stessi passaggi su VM, dual boot o installazione diretta.
- **Piattaforme:** amd64 e **arm64** (Raspberry Pi, VM Kali su Apple Silicon) sono testate in CI. I binari release scelgono la CPU giusta tramite `{arch}` in `release.list`. **WSL** è supportato ma non testato in CI: `update-all` salta il controllo kernel e la pulizia del journal quando systemd è spento, e chiede di riavviare WSL (`wsl --shutdown`) invece della macchina.

> ⚠️ **Installazione per-utente** - configura il *tuo* utente, non tutto il sistema:
> - `update-all` è agganciato al **tuo** `~/.zshrc`
> - manifesti locali + `npm.list` / `pip.list` stanno in `~/.config/kali-setup/`
> - `/opt/pentest-tools` è di proprietà dell'utente che ha lanciato `setup.sh`
>
> È legato al tuo account: **se ricrei o cambi utente lo perdi** - quindi fai backup di `~/.config/kali-setup/` se la macchina conta. Un'installazione condivisa system-wide non è supportata di default (andrebbe agganciata a `/etc/zsh/zshrc` con `/opt` di gruppo).

---

## `> TROUBLESHOOTING`

**`⚠ kali-setup: pull skipped` / `upstream history was rewritten`** - la storia del repo su GitHub è stata schiacciata (squash), quindi il clone locale non ha più commit in comune.
- `update-all` lo sistema da solo: se il clone non ha modifiche locali, si riallinea a GitHub e conserva la vecchia storia in un tag `backup/pre-rewrite-*`.
- Se non riesce a riallinearsi (modifiche locali, o un clone il cui `update-all` non ha questo controllo): riallinea a mano (salva prima le modifiche locali):
  ```zsh
  git -C "$KALI_SETUP_REPO" fetch && git -C "$KALI_SETUP_REPO" reset --hard origin/main
  ```
  `~/.config/kali-setup/` e `/opt/pentest-tools` stanno fuori dal repo e non vengono toccati.

**`Permission denied` su `/opt/pentest-tools`** - appartiene all'utente che ha lanciato `setup.sh`. Se lavori con un altro utente o un tool è stato scritto lì con `sudo`, riprendine la proprietà con
```zsh
sudo chown -R "$USER": /opt/pentest-tools
```

**Comando non trovato subito dopo `setup.sh`** - la shell corrente ha ancora il vecchio PATH. Apri una nuova shell o `source ~/.zshrc`; poi verifica con `echo $PATH | tr ':' '\n' | grep .local/bin`.

**BloodHound CE** (installato da `tools/apt.list`): `sudo bloodhound-start`, aspetta qualche minuto, poi apri http://localhost:8080 - login `admin` / `admin` e imposta una nuova password al primo accesso. La configurazione di Neo4j/PostgreSQL è automatica (password Neo4j casuale in `/etc/bhapi/bhapi.json`); gli aggiornamenti conservano configurazione e dati. `sudo bloodhound-stop` quando hai finito. `setup.sh` / `update-all` stampano questo promemoria a fine run quando lo installano.

**BloodHound CE chiede `Neo4j user [neo4j]:`** - i dati di Neo4j e `/etc/bhapi/bhapi.json` rimasti da un'installazione precedente di BloodHound hanno una password diversa (`apt remove` li conserva entrambi). Ripartenza pulita - **cancella tutti i dati di BloodHound/Neo4j**:
```zsh
sudo bloodhound-stop; sudo neo4j stop
sudo rm -rf /etc/neo4j/data/databases /etc/neo4j/data/transactions
sudo -u postgres dropdb --if-exists bloodhound
sudo apt purge -y bloodhound
update-all          # lo reinstalla da tools/apt.list
sudo bloodhound-start
```

**PostgreSQL: `collation version mismatch` / `template database "template1" has a collation version mismatch`** - glibc è stata aggiornata e PostgreSQL rifiuta di creare database finché i suoi indici non vengono ricostruiti (BloodHound CE, Metasploit). `update-all` se ne accorge e stampa questa correzione, che non cancella nulla:
```zsh
for db in $(sudo -u postgres psql -Atc "SELECT datname FROM pg_database WHERE datallowconn"); do
  sudo -u postgres psql -d "$db" -c "REINDEX DATABASE \"$db\"" -c "ALTER DATABASE \"$db\" REFRESH COLLATION VERSION"
done
```

**Manca un tool dichiarato (`secretsdump.py`, `nxc`…)** - lancia `update-all --only apt,pipx`: installa tutto ciò che dichiarano `tools/apt.list` / `tools/pipx.list`. Poi apri una nuova shell; `~/.local/bin` deve essere nel PATH (vedi sopra).

---

## `> TREE`

```
kali-setup/
├── setup.sh              # orchestratore: audit → fix → tools → arm
├── uninstall.sh          # scollega update-all + rimuove symlink (--purge rimuove anche i tool)
├── bin/tools-sync.sh     # gestore /opt/pentest-tools (git + release, dedup, prune, import)
├── bin/pkg-sync.sh       # tool apt + pipx dai manifesti (doppioni, obsoleti, non dichiarati)
├── tools/{apt,pipx,git,release}.list   # manifesti CONDIVISI
├── shell/update-all.zsh  # update-all() · single source of truth
├── tests/tools-sync.bats # test unit bats (funzioni pure)
├── tests/e2e.sh          # test end-to-end su un container Kali pulito
├── docs/index.html       # landing hacker (GitHub Pages, opzionale)
├── .github/workflows/shellcheck.yml   # CI lint + bats
├── .github/workflows/e2e.yml          # CI installazione su Kali pulita (push + settimanale)
├── README.md · README.it.md · CHANGELOG.md · CONTRIBUTING.md · LICENSE
└── assets/banner.svg
```

Locali, per-macchina (fuori dal repo): `~/.config/kali-setup/{local.pipx.list,local.git.list,local.release.list,npm.list,pip.list}`

---

## `> CONTRIBUTING` · `> LICENSE`

Vedi [CONTRIBUTING.md](CONTRIBUTING.md) - la CI gira `shellcheck` + `zsh -n` su ogni push/PR.
Licenza [MIT](LICENSE) © SysK69.

---

<div align="center">

`[ crafted for the terminal · no GUI required ]`

<sub>Realizzato con l'aiuto di Claude (Anthropic).</sub>

</div>
