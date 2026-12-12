#!/usr/bin/env bash
#
# Caelestia monorepo installer for CachyOS / Arch Linux.
#
# Designed to be run from a clean TTY installation (no desktop environment):
#
#   git clone https://github.com/mora1ss/caelestia.git
#   cd caelestia
#   ./install.sh
#
# It installs the dotfiles, builds and installs the shell from ./shell,
# installs packages from the repositories and the AUR, applies the default
# Caelestia theme and optionally configures greetd + tuigreet + uwsm.
#
# License: GPL-3.0-only (same as upstream Caelestia).

set -Eeuo pipefail

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$SCRIPT_DIR"
MANIFEST="$REPO_ROOT/manifest.toml"
SHELL_DIR="$REPO_ROOT/shell"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/caelestia"
LOG_FILE="$STATE_DIR/install.log"
BACKUP_ROOT="$HOME/.caelestia-backups"
PICTURES_DIR="${XDG_PICTURES_DIR:-$HOME/Pictures}"
VIDEOS_DIR="${XDG_VIDEOS_DIR:-$HOME/Videos}"
USER_NAME="${USER:-$(id -un)}"

# Runtime options
ASSUME_YES=0
DRY_RUN=0
UPDATE_MODE=0
ENABLE_GREETD=1
USE_AUR_SHELL=0
COMPONENTS_ARG=""
GREETD_SET=0
AUR_SHELL_SET=0
# Set when the sync database was available during package classification;
# forces paru to build AUR targets instead of resolving repo providers.
AUR_FORCE=0

# Lists filled at runtime
EXTRA_COMPONENTS=()
COMP_ORDER=()
declare -A COMP_DEFAULT=()

# pacman --noconfirm answers "no" to conflict questions and aborts the whole
# transaction, which stops unattended installs (e.g. pipewire-jack replacing
# jack2). The undocumented --ask=4 option inverts the default answer of the
# ALPM_QUESTION_CONFLICT_PKG question (1 << 2), so pacman removes the
# conflicting package instead. Keep a map of the conflicts we expect so they
# are logged explicitly before the transaction.
declare -A CONFLICT_ALTS=(
    [pipewire-jack]="jack2 jack pipewire-jack-client"
    [pipewire-pulse]="pulseaudio"
    [wireplumber]="pipewire-media-session"
    [quickshell-git]="quickshell noctalia-qs"
)

# Temp files are cleaned up on exit
PY_HELPER=""
TMP_DIR=""

# ---------------------------------------------------------------------------
# Output helpers
# ---------------------------------------------------------------------------

if [[ -t 1 ]]; then
    C_RESET=$'\033[0m'
    C_BOLD=$'\033[1m'
    C_CYAN=$'\033[38;2;150;241;241m'
    C_GREEN=$'\033[38;2;150;220;150m'
    C_YELLOW=$'\033[38;2;240;210;120m'
    C_RED=$'\033[38;2;240;120;120m'
else
    C_RESET=""
    C_BOLD=""
    C_CYAN=""
    C_GREEN=""
    C_YELLOW=""
    C_RED=""
fi

info() { printf '%s==>%s %s\n' "$C_CYAN" "$C_RESET" "$*"; }
ok()   { printf '%s  ok%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '%swarn%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
die()  { printf '%s erro%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; exit 1; }
section() { printf '\n%s%s%s\n' "$C_BOLD" "$*" "$C_RESET"; }

on_error() {
    local code=$?
    local line=${1:-?}
    printf '%s erro%s falha na linha %s (código %s). Consulte %s\n' \
        "$C_RED" "$C_RESET" "$line" "$code" "$LOG_FILE" >&2
}
trap 'on_error $LINENO' ERR

cleanup() {
    if [[ -n "$PY_HELPER" && -f "$PY_HELPER" ]]; then
        rm -f "$PY_HELPER"
    fi
    if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup EXIT

usage() {
    cat <<'EOF'
Uso: ./install.sh [opções]

Opções:
  -y, --yes                Não faz perguntas (usa os padrões)
      --components=LISTA   Componentes opcionais separados por vírgula
                           (ex.: spotify,nvim,zed) ou "all"/"none"
      --no-greetd          Não configura greetd/tuigreet (login manual no TTY)
      --aur-shell          Instala caelestia-shell do AUR em vez de compilar ./shell
      --update             Atualiza o sistema, rebuilda o shell e redesploya os dots
      --dry-run            Mostra o que seria feito, sem alterar o sistema
  -h, --help               Mostra esta ajuda

Exemplos:
  ./install.sh                         # instalação interativa
  ./install.sh --yes                   # instalação padrão sem perguntas
  ./install.sh --components=all        # instala todos os componentes opcionais
  ./install.sh --no-greetd             # instala sem login gráfico
  ./install.sh --update                # atualiza uma instalação existente
EOF
}

# ---------------------------------------------------------------------------
# Command helpers (dry-run aware)
# ---------------------------------------------------------------------------

print_cmd() {
    printf '%s[dry-run]%s ' "$C_YELLOW" "$C_RESET"
    printf '%q ' "$@"
    printf '\n'
}

run() {
    if ((DRY_RUN)); then
        print_cmd "$@"
    else
        "$@"
    fi
}

sudo_run() {
    if ((DRY_RUN)); then
        print_cmd sudo "$@"
    else
        sudo "$@"
    fi
}

# Install a root-owned file from stdin with the given mode.
install_root_file() {
    local dest=$1 mode=${2:-644} tmp
    if ((DRY_RUN)); then
        info "[dry-run] escreveria $dest"
        cat >/dev/null
        return 0
    fi
    tmp=$(mktemp)
    cat >"$tmp"
    sudo install -Dm"$mode" "$tmp" "$dest"
    rm -f "$tmp"
}

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------

parse_args() {
    while (($#)); do
        case "$1" in
            -y|--yes)
                ASSUME_YES=1
                ;;
            --components=*)
                COMPONENTS_ARG=${1#*=}
                ;;
            --components)
                shift
                [[ $# -gt 0 ]] || die "--components exige um valor"
                COMPONENTS_ARG=$1
                ;;
            --no-greetd)
                ENABLE_GREETD=0
                GREETD_SET=1
                ;;
            --greetd)
                ENABLE_GREETD=1
                GREETD_SET=1
                ;;
            --aur-shell)
                USE_AUR_SHELL=1
                AUR_SHELL_SET=1
                ;;
            --local-shell)
                USE_AUR_SHELL=0
                AUR_SHELL_SET=1
                ;;
            --update)
                UPDATE_MODE=1
                ;;
            --dry-run)
                DRY_RUN=1
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                die "opção desconhecida: $1 (use --help)"
                ;;
        esac
        shift
    done
}

# ---------------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------------

preflight() {
    section "Verificação inicial"

    [[ $EUID -ne 0 ]] || die "não execute como root. Rode como o seu usuário normal; o script usa sudo quando necessário."

    command -v sudo >/dev/null 2>&1 || die "sudo não encontrado"
    command -v pacman >/dev/null 2>&1 || die "pacman não encontrado (este instalador é para CachyOS/Arch)"

    [[ -n ${HOME:-} && -d $HOME ]] || die "HOME inválido; execute como um usuário normal com home configurado"
    [[ -w $HOME ]] || die "sem permissão de escrita em $HOME"

    [[ -f "$MANIFEST" ]] || die "manifest.toml não encontrado em $REPO_ROOT"
    [[ -f "$SHELL_DIR/CMakeLists.txt" ]] || die "shell/CMakeLists.txt não encontrado em $SHELL_DIR"

    # shellcheck disable=SC1091
    source /etc/os-release
    case "${ID:-} ${ID_LIKE:-}" in
        *arch*|*cachyos*) ;;
        *) warn "distribuição não reconhecida (${PRETTY_NAME:-desconhecida}); continuando mesmo assim" ;;
    esac

    if ((DRY_RUN)); then
        info "modo dry-run: nenhuma alteração será feita no sistema"
    else
        info "pedindo credenciais sudo..."
        sudo -v || die "não foi possível obter sudo"
    fi

    if command -v curl >/dev/null 2>&1; then
        if ! curl -fsS --max-time 15 https://aur.archlinux.org/rpc/ >/dev/null 2>&1; then
            warn "não foi possível contatar o AUR; pacotes do AUR podem falhar"
        fi
    fi

    local avail_kb
    avail_kb=$(df -Pk / | awk 'NR==2 {print $4}')
    if [[ ${avail_kb:-0} -lt 5000000 ]]; then
        warn "menos de 5 GiB livres em /; a compilação do shell e dos pacotes AUR pode falhar"
    fi
}

setup_logging() {
    mkdir -p "$STATE_DIR"
    TMP_DIR=$(mktemp -d)
    # Keep stdin untouched so interactive prompts still work.
    exec > >(tee -a "$LOG_FILE") 2>&1
    info "log: $LOG_FILE"
}

# ---------------------------------------------------------------------------
# Embedded Python manifest helper
# ---------------------------------------------------------------------------

write_python_helper() {
    command -v python3 >/dev/null 2>&1 || die "python3 não encontrado; instale o pacote python"
    [[ -n "$TMP_DIR" ]] || TMP_DIR=$(mktemp -d)
    PY_HELPER="$TMP_DIR/manifest.py"

    cat >"$PY_HELPER" <<'PY'
#!/usr/bin/env python3
"""Small helper to read manifest.toml and deploy dotfiles.

This mirrors the relevant behaviour of caelestia-cli's manifest/deployer so
the installer can work directly from this repository without cloning the
dots again.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import tomllib
from pathlib import Path
from string import Template

XDG_DEFAULTS = {
    "XDG_CONFIG_HOME": str(Path.home() / ".config"),
    "XDG_DATA_HOME": str(Path.home() / ".local/share"),
    "XDG_STATE_HOME": str(Path.home() / ".local/state"),
    "XDG_CACHE_HOME": str(Path.home() / ".cache"),
}
GLOB_MAGIC = re.compile(r"[*?[]")
LOCAL_PREFIX = "local:"


def warn(msg: str) -> None:
    print(f"warn {msg}", file=sys.stderr)


def expand(text: str) -> Path:
    env = {**XDG_DEFAULTS, **os.environ}
    return Path(Template(text).safe_substitute(env)).expanduser()


def expanded_dests(dest: str) -> list[Path]:
    expanded = expand(dest)
    if not GLOB_MAGIC.search(str(expanded)):
        return [expanded]

    parts = expanded.parts
    glob_idx = max(i for i, part in enumerate(parts) if GLOB_MAGIC.search(part))
    pattern = str(Path(*parts[: glob_idx + 1]))
    tail = parts[glob_idx + 1 :]
    matches = sorted(glob.glob(pattern))
    if tail:
        matches = [match for match in matches if Path(match).is_dir()]
    return [Path(match, *tail) for match in matches]


class Manifest:
    def __init__(self, path: Path) -> None:
        raw = tomllib.loads(path.read_text())
        self.packages: list[str] = list(raw.get("packages", []))
        self.components: dict[str, dict] = {}
        for comp in raw.get("components", []):
            name = comp.get("name")
            if not name:
                continue
            self.components[name] = {
                "name": name,
                "default": bool(comp.get("default", False)),
                "packages": list(comp.get("packages", [])),
                "entries": list(comp.get("entries", [])),
                "post_package": list(comp.get("post_package", [])),
                "post_install": list(comp.get("post_install", [])),
                "post_update": list(comp.get("post_update", [])),
            }

    def enabled(self, enable_csv: str) -> list[str]:
        requested = {item.strip() for item in enable_csv.split(",") if item.strip()}
        unknown = requested - set(self.components)
        if unknown:
            raise SystemExit(f"componentes desconhecidos: {', '.join(sorted(unknown))}")
        defaults = {name for name, comp in self.components.items() if comp["default"]}
        enabled = defaults | requested
        return [name for name in self.components if name in enabled]

    def all_packages(self, enabled: list[str]) -> list[str]:
        seen: set[str] = set()
        result: list[str] = []
        for pkg in (*self.packages, *(p for name in enabled for p in self.components[name]["packages"])):
            if pkg in seen:
                continue
            seen.add(pkg)
            result.append(pkg)
        return result

    def local_packages(self, enabled: list[str]) -> list[str]:
        return [p[len(LOCAL_PREFIX) :] for p in self.all_packages(enabled) if p.startswith(LOCAL_PREFIX)]

    def remote_packages(self, enabled: list[str]) -> list[str]:
        return [p for p in self.all_packages(enabled) if not p.startswith(LOCAL_PREFIX)]

    def entries(self, enabled: list[str]) -> list[dict]:
        result: list[dict] = []
        for name in enabled:
            result.extend(self.components[name]["entries"])
        return result

    def hooks(self, enabled: list[str], kind: str) -> list[str]:
        result: list[str] = []
        for name in enabled:
            result.extend(self.components[name][kind])
        return result


def place_file(src: Path, dest: Path) -> None:
    if dest.is_dir() and not dest.is_symlink():
        shutil.rmtree(dest)

    dest.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=dest.parent)
    os.close(fd)
    try:
        shutil.copy2(src, tmp_name)
        Path(tmp_name).replace(dest)
    except BaseException:
        Path(tmp_name).unlink(missing_ok=True)
        raise


def place(src: Path, dest: Path) -> None:
    if src.is_dir():
        if dest.is_symlink() or dest.is_file():
            dest.unlink()
        dest.mkdir(parents=True, exist_ok=True)
        for path in src.rglob("*"):
            if path.is_file():
                place_file(path, dest / path.relative_to(src))
            elif path.is_dir():
                (dest / path.relative_to(src)).mkdir(parents=True, exist_ok=True)
    else:
        place_file(src, dest)


def backup(dest: Path, backup_root: Path, done: set[str]) -> None:
    key = str(dest)
    if key in done or not (dest.exists() or dest.is_symlink()):
        return
    done.add(key)

    try:
        rel = dest.relative_to(Path.home())
    except ValueError:
        rel = Path(str(dest).lstrip("/"))

    target = backup_root / rel
    target.parent.mkdir(parents=True, exist_ok=True)
    if dest.is_dir() and not dest.is_symlink():
        shutil.copytree(dest, target, symlinks=True, dirs_exist_ok=True)
    else:
        shutil.copy2(dest, target, follow_symlinks=False)
    print(f"BACKUP\t{dest}\t{target}")


def deploy(args: argparse.Namespace, manifest: Manifest, enabled: list[str]) -> None:
    root = Path(args.root).resolve()
    dry_run = args.dry_run
    backup_root = Path.home() / ".caelestia-backups" / time.strftime("%Y%m%d-%H%M%S")
    backed_up: set[str] = set()
    placed = 0

    for entry in manifest.entries(enabled):
        src = expand(entry["src"])
        if not src.is_absolute():
            src = root / src
        if not src.exists():
            warn(f"origem ausente, ignorando: {entry['src']}")
            continue

        dests = expanded_dests(entry["dest"])
        if not dests:
            warn(f"destino sem correspondência, ignorando: {entry['dest']}")
            continue

        for dest in dests:
            if dry_run:
                print(f"PLAN\t{dest}\t{entry['src']}")
                continue
            backup(dest, backup_root, backed_up)
            place(src, dest)
            print(f"COPY\t{dest}\t{entry['src']}")
            placed += 1

    if not dry_run:
        print(f"DEPLOYED\t{placed}")


def hooks(args: argparse.Namespace, manifest: Manifest, enabled: list[str]) -> None:
    env = {**os.environ, "CAELESTIA_DOTS": str(Path(args.root).resolve())}
    for hook in manifest.hooks(enabled, f"post_{args.kind}"):
        print(f"HOOK\t{hook}")
        if args.dry_run:
            continue
        result = subprocess.run(hook, shell=True, env=env)
        if result.returncode != 0:
            warn(f"hook falhou ({result.returncode}): {hook}")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["components", "packages", "locals", "entries", "deploy", "hooks"])
    parser.add_argument("--root", required=True)
    parser.add_argument("--enable", default="")
    parser.add_argument("--kind", default="", choices=["", "package", "install", "update"])
    parser.add_argument("--dry-run", action="store_true")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    manifest = Manifest(Path(args.root) / "manifest.toml")
    enabled = manifest.enabled(args.enable)

    if args.command == "components":
        for name, comp in manifest.components.items():
            print(f"{name}\t{1 if comp['default'] else 0}")
    elif args.command == "packages":
        for pkg in manifest.remote_packages(enabled):
            print(pkg)
    elif args.command == "locals":
        for local in manifest.local_packages(enabled):
            print(local)
    elif args.command == "entries":
        for entry in manifest.entries(enabled):
            print(f"{entry['src']}\t{entry['dest']}")
    elif args.command == "deploy":
        deploy(args, manifest, enabled)
    elif args.command == "hooks":
        if not args.kind:
            raise SystemExit("--kind é obrigatório para o comando hooks")
        hooks(args, manifest, enabled)


if __name__ == "__main__":
    main()
PY

    chmod +x "$PY_HELPER"
}

pyhelper() {
    python3 "$PY_HELPER" "$@"
}

# ---------------------------------------------------------------------------
# Component selection
# ---------------------------------------------------------------------------

load_components() {
    local name default
    while IFS=$'\t' read -r name default; do
        [[ -z "$name" ]] && continue
        COMP_ORDER+=("$name")
        COMP_DEFAULT["$name"]=$default
    done < <(pyhelper components --root "$REPO_ROOT")
}

load_previous_options() {
    ((UPDATE_MODE)) || return 0

    local components_file="$STATE_DIR/components" options_file="$STATE_DIR/options"

    if [[ -z "$COMPONENTS_ARG" && -f "$components_file" ]]; then
        COMPONENTS_ARG=$(<"$components_file")
    fi

    if [[ -f "$options_file" ]]; then
        local key value
        while IFS='=' read -r key value; do
            case "$key" in
                greetd)  ((GREETD_SET)) || ENABLE_GREETD=$value ;;
                aur_shell) ((AUR_SHELL_SET)) || USE_AUR_SHELL=$value ;;
            esac
        done <"$options_file"
    fi
}

parse_components_arg() {
    local arg=$1 token
    local -a tokens
    IFS=',' read -r -a tokens <<<"$arg"
    for token in "${tokens[@]}"; do
        token=${token//[[:space:]]/}
        [[ -z "$token" ]] && continue
        case "$token" in
            all)
                local name
                for name in "${COMP_ORDER[@]}"; do
                    [[ ${COMP_DEFAULT[$name]} -eq 0 ]] && EXTRA_COMPONENTS+=("$name")
                done
                ;;
            none)
                EXTRA_COMPONENTS=()
                ;;
            *)
                [[ -n ${COMP_DEFAULT[$token]+x} ]] || die "componente desconhecido: $token"
                [[ ${COMP_DEFAULT[$token]} -eq 0 ]] && EXTRA_COMPONENTS+=("$token")
                ;;
        esac
    done
}

select_components() {
    section "Componentes"

    load_previous_options

    if [[ -n "$COMPONENTS_ARG" ]]; then
        parse_components_arg "$COMPONENTS_ARG"
    elif ((ASSUME_YES)); then
        EXTRA_COMPONENTS=()
    else
        local -a optional=()
        local name
        for name in "${COMP_ORDER[@]}"; do
            [[ ${COMP_DEFAULT[$name]} -eq 0 ]] && optional+=("$name")
        done

        if ((${#optional[@]})); then
            local i
            printf 'Componentes opcionais disponíveis:\n'
            for i in "${!optional[@]}"; do
                printf '  %d) %s\n' "$((i + 1))" "${optional[$i]}"
            done
            printf '\n'

            local answer token idx
            local -a tokens=()
            while true; do
                read -r -p "Quais habilitar? (números/nomes separados por vírgula, 'all', ou Enter para nenhum): " answer || answer=""
                answer=${answer:-none}
                EXTRA_COMPONENTS=()
                local valid=1
                IFS=',' read -r -a tokens <<<"$answer"
                for token in "${tokens[@]}"; do
                    token=${token//[[:space:]]/}
                    [[ -z "$token" ]] && continue
                    if [[ "$token" == "none" ]]; then
                        EXTRA_COMPONENTS=()
                        break
                    elif [[ "$token" == "all" ]]; then
                        EXTRA_COMPONENTS=("${optional[@]}")
                        break
                    elif [[ "$token" =~ ^[0-9]+$ ]]; then
                        idx=$((token - 1))
                        if ((idx >= 0 && idx < ${#optional[@]})); then
                            EXTRA_COMPONENTS+=("${optional[$idx]}")
                        else
                            warn "número inválido: $token"
                            valid=0
                        fi
                    elif [[ -n ${COMP_DEFAULT[$token]+x} ]]; then
                        [[ ${COMP_DEFAULT[$token]} -eq 0 ]] && EXTRA_COMPONENTS+=("$token")
                    else
                        warn "componente desconhecido: $token"
                        valid=0
                    fi
                done
                ((valid)) && break
            done
        fi
    fi

    # uwsm is required for the greetd session and is harmless without greetd.
    [[ -n ${COMP_DEFAULT[uwsm]+x} ]] || die "componente uwsm ausente do manifest"
    local component found=0
    for component in "${EXTRA_COMPONENTS[@]}"; do
        [[ "$component" == "uwsm" ]] && found=1
    done
    ((found)) || EXTRA_COMPONENTS+=("uwsm")

    info "componentes opcionais: ${EXTRA_COMPONENTS[*]:-nenhum}"

    if ((DRY_RUN)); then
        return 0
    fi

    mkdir -p "$STATE_DIR"
    local IFS=,
    printf '%s\n' "${EXTRA_COMPONENTS[*]}" >"$STATE_DIR/components"
    printf 'greetd=%s\naur_shell=%s\n' "$ENABLE_GREETD" "$USE_AUR_SHELL" >"$STATE_DIR/options"
}

components_csv() {
    local IFS=,
    printf '%s' "${EXTRA_COMPONENTS[*]}"
}

# ---------------------------------------------------------------------------
# Package installation
# ---------------------------------------------------------------------------

# Packages needed to build and run the shell. The manifest covers the dots
# themselves; this list covers the shell source and the installer.
SHELL_PACKAGES=(
    caelestia-cli
    quickshell-git
    ddcutil
    brightnessctl
    libcava
    networkmanager
    lm_sensors
    aubio
    libpipewire
    libqalculate
    power-profiles-daemon
    ttf-material-symbols-variable
    ttf-rubik-vf
    ttf-cascadia-code-nerd
    qt6-base
    qt6-declarative
    qt6-imageformats
    qt6-multimedia
    qt6-svg
    qt6-wayland
    qt6-shadertools
    swappy
    fish
    bash
    cmake
    ninja
    pkgconf
    gcc
)

EXTRA_REPO_PACKAGES=(
    base-devel
    git
    curl
    jq
    python
    uwsm
    dconf
    libnotify
    ffmpeg
    inotify-tools
    procps-ng
    dart-sass
    gpu-screen-recorder
    grim
    slurp
    fuzzel
    python-pillow
)

EXTRA_AUR_PACKAGES=(
    quickshell-git
    caelestia-cli
    libcava
    papirus-folders
    python-materialyoucolor
    qt6-m3shapes-git
    darkly-bin
    qtengine
    ttf-rubik-vf
    sweet-cursors-git
    sweet-cursors-hyprcursor-git
)

bootstrap_base() {
    section "Bootstrap"

    if ((DRY_RUN)); then
        print_cmd sudo pacman -Syu --noconfirm
        print_cmd sudo pacman -S --needed --noconfirm base-devel git curl jq python
        return 0
    fi

    sudo pacman -Syu --noconfirm
    sudo pacman -S --needed --noconfirm base-devel git curl jq python

    if ! command -v paru >/dev/null 2>&1; then
        info "instalando paru..."
        if pacman -Si paru >/dev/null 2>&1; then
            sudo pacman -S --needed --noconfirm paru
        else
            local dir="$TMP_DIR/paru"
            git clone --depth 1 https://aur.archlinux.org/paru.git "$dir"
            (cd "$dir" && makepkg -si --noconfirm)
            rm -rf "$dir"
        fi
    fi
}

report_conflict_replacements() {
    local pkg alt name
    local -A installed=()
    while IFS= read -r name; do
        [[ -n "$name" ]] && installed[$name]=1
    done < <(pacman -Qq)
    for pkg in "${REPO_PACKAGES[@]}" "${AUR_PACKAGES[@]}"; do
        for alt in ${CONFLICT_ALTS[$pkg]:-}; do
            if [[ -n ${installed[$alt]+x} ]]; then
                warn "$alt será substituído por $pkg (conflito de pacotes)"
                break
            fi
        done
    done
}

collect_packages() {
    local csv
    csv=$(components_csv)

    local -a manifest_packages=()
    mapfile -t manifest_packages < <(pyhelper packages --root "$REPO_ROOT" --enable "$csv")

    local -a all=()
    all+=("${manifest_packages[@]}")
    all+=("${SHELL_PACKAGES[@]}")
    all+=("${EXTRA_REPO_PACKAGES[@]}")
    all+=("${EXTRA_AUR_PACKAGES[@]}")
    ((ENABLE_GREETD)) && all+=(greetd greetd-tuigreet)
    ((USE_AUR_SHELL)) && all+=(caelestia-shell)
    # Deduplicate while preserving order.
    local -a unique=()
    local pkg
    declare -A seen=()
    for pkg in "${all[@]}"; do
        [[ -z "$pkg" ]] && continue
        [[ -n ${seen[$pkg]+x} ]] && continue
        seen[$pkg]=1
        unique+=("$pkg")
    done

    # Classify by exact package name. `pacman -Si` resolves provides, so on
    # CachyOS the target quickshell-git matches noctalia-qs (which provides
    # quickshell-git) and would install the wrong shell. Quickshell's README
    # requires the git version, so quickshell-git must come from the AUR.
    local -A repo_names=()
    local repo_name repo_list=""
    repo_list=$(pacman -Slq 2>/dev/null || true)
    if [[ -n "$repo_list" ]]; then
        AUR_FORCE=1
        while IFS= read -r repo_name; do
            [[ -n "$repo_name" ]] && repo_names[$repo_name]=1
        done <<<"$repo_list"
    fi

    REPO_PACKAGES=()
    AUR_PACKAGES=()
    for pkg in "${unique[@]}"; do
        if ((${#repo_names[@]})); then
            if [[ -n ${repo_names[$pkg]+x} ]]; then
                REPO_PACKAGES+=("$pkg")
            else
                AUR_PACKAGES+=("$pkg")
            fi
        elif pacman -Si "$pkg" >/dev/null 2>&1; then
            # Fallback for systems without a sync database.
            REPO_PACKAGES+=("$pkg")
        else
            AUR_PACKAGES+=("$pkg")
        fi
    done

    report_conflict_replacements

    LOCAL_PACKAGES=()
    mapfile -t LOCAL_PACKAGES < <(pyhelper locals --root "$REPO_ROOT" --enable "$csv")
}

install_packages() {
    info "coletando pacotes do manifest e do shell..."
    collect_packages

    section "Pacotes"
    printf 'Repositórios (%d): %s\n' "${#REPO_PACKAGES[@]}" "${REPO_PACKAGES[*]}"
    printf 'AUR (%d): %s\n' "${#AUR_PACKAGES[@]}" "${AUR_PACKAGES[*]}"
    printf 'PKGBUILDs locais (%d): %s\n' "${#LOCAL_PACKAGES[@]}" "${LOCAL_PACKAGES[*]:-nenhum}"

    local -a aur_flags=(--needed --noconfirm --ask=4 --sudoloop --skipreview --pgpfetch --removemake)
    ((AUR_FORCE)) && aur_flags=(--aur "${aur_flags[@]}")

    if ((DRY_RUN)); then
        print_cmd sudo pacman -S --needed --noconfirm --ask=4 "${REPO_PACKAGES[@]}"
        print_cmd paru -S "${aur_flags[@]}" "${AUR_PACKAGES[@]}"
        return 0
    fi

    if ((${#REPO_PACKAGES[@]})); then
        sudo pacman -S --needed --noconfirm --ask=4 "${REPO_PACKAGES[@]}"
    fi

    if ((${#AUR_PACKAGES[@]})); then
        paru -S "${aur_flags[@]}" "${AUR_PACKAGES[@]}"
    fi

    local dir
    for dir in "${LOCAL_PACKAGES[@]}"; do
        info "compilando pacote local: $dir"
        (cd "$REPO_ROOT/$dir" && makepkg -sif --noconfirm)
    done
}

# ---------------------------------------------------------------------------
# Shell build
# ---------------------------------------------------------------------------

build_shell() {
    section "Shell"

    if ((USE_AUR_SHELL)); then
        info "usando caelestia-shell do AUR (--aur-shell); build local ignorado"
        return 0
    fi

    local version revision build_dir
    version=$(tr -d '[:space:]' <"$SHELL_DIR/VERSION")
    revision=$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || echo unknown)
    build_dir="$SHELL_DIR/build"

    info "compilando caelestia-shell $version ($revision)"
    run cmake -S "$SHELL_DIR" -B "$build_dir" -G Ninja \
        -DCMAKE_BUILD_TYPE=RelWithDebInfo \
        -DCMAKE_INSTALL_PREFIX=/ \
        -DVERSION="$version" \
        -DGIT_REVISION="$revision" \
        -DDISTRIBUTOR="caelestia-fork"
    run cmake --build "$build_dir" --parallel "$(nproc)"
    sudo_run cmake --install "$build_dir"

    if ((!DRY_RUN)); then
        local installed_qml
        for installed_qml in /etc/xdg/quickshell/caelestia/shell.qml \
            /usr/share/xdg/quickshell/caelestia/shell.qml \
            /usr/local/etc/xdg/quickshell/caelestia/shell.qml; do
            [[ -f "$installed_qml" ]] && break
        done
        if [[ ! -f "$installed_qml" ]]; then
            die "build do shell terminou mas shell.qml não foi encontrado em /etc/xdg/quickshell/caelestia"
        fi
    fi
    ok "caelestia-shell instalado"
}

# ---------------------------------------------------------------------------
# Dotfiles deployment
# ---------------------------------------------------------------------------

deploy_dotfiles() {
    section "Dotfiles"

    local csv
    csv=$(components_csv)

    if ((UPDATE_MODE)); then
        info "modo atualização: rodando hooks post_update"
    else
        info "rodando hooks post_package"
        if ((DRY_RUN)); then
            pyhelper hooks --root "$REPO_ROOT" --enable "$csv" --kind package --dry-run
        else
            pyhelper hooks --root "$REPO_ROOT" --enable "$csv" --kind package
        fi
    fi

    info "copiando configurações (backup em $BACKUP_ROOT)"
    if ((DRY_RUN)); then
        pyhelper deploy --root "$REPO_ROOT" --enable "$csv" --dry-run
    else
        pyhelper deploy --root "$REPO_ROOT" --enable "$csv"
    fi

    if ((!DRY_RUN)); then
        mkdir -p "$CONFIG_HOME/caelestia"
        if [[ ! -f "$CONFIG_HOME/caelestia/hypr-vars.lua" ]]; then
            local cursor_theme="sweet-cursors"
            if [[ -d /usr/share/icons/Sweet-cursors ]]; then
                cursor_theme="Sweet-cursors"
            elif [[ -d /usr/share/icons/Sweet-cursors-hyprcursor ]]; then
                cursor_theme="Sweet-cursors-hyprcursor"
            fi
            # The default editor in variables.lua is codium, but vscodium is an
            # optional component. Fall back to micro, which is always installed.
            local editor="micro"
            command -v codium >/dev/null 2>&1 && editor="codium"
            printf 'return {\n  cursorTheme = "%s",\n  editor = "%s",\n}\n' \
                "$cursor_theme" "$editor" >"$CONFIG_HOME/caelestia/hypr-vars.lua"
        fi
        [[ -f "$CONFIG_HOME/caelestia/hypr-user.lua" ]] || : >"$CONFIG_HOME/caelestia/hypr-user.lua"
        [[ -f "$CONFIG_HOME/caelestia/user-config.fish" ]] || : >"$CONFIG_HOME/caelestia/user-config.fish"
    fi

    if ((UPDATE_MODE)); then
        if ((DRY_RUN)); then
            pyhelper hooks --root "$REPO_ROOT" --enable "$csv" --kind update --dry-run
        else
            pyhelper hooks --root "$REPO_ROOT" --enable "$csv" --kind update
        fi
    else
        if ((DRY_RUN)); then
            pyhelper hooks --root "$REPO_ROOT" --enable "$csv" --kind install --dry-run
        else
            pyhelper hooks --root "$REPO_ROOT" --enable "$csv" --kind install
        fi
    fi
}

# ---------------------------------------------------------------------------
# Theme and wallpaper
# ---------------------------------------------------------------------------

generate_hypr_scheme() {
    local scheme_json="$STATE_DIR/scheme.json"
    local scheme_lua="$CONFIG_HOME/hypr/scheme/current.lua"

    if ((DRY_RUN)); then
        print_cmd python3 -c "gerar $scheme_lua a partir de $scheme_json"
        return 0
    fi

    [[ -f "$scheme_json" ]] || { warn "scheme.json não encontrado; mantendo hypr/scheme/default.lua"; return 0; }

    python3 - "$scheme_json" "$scheme_lua" <<'PY'
import json
import sys
from pathlib import Path

data = json.loads(Path(sys.argv[1]).read_text())
colours = data["colours"]
out = Path(sys.argv[2])
out.parent.mkdir(parents=True, exist_ok=True)
with out.open("w") as f:
    f.write("return {\n")
    for key, value in colours.items():
        f.write(f'    {key} = "{value}",\n')
    f.write("}\n")
PY

    rm -f "$CONFIG_HOME/hypr/scheme/current.conf"
    ok "cores do Hyprland geradas em $scheme_lua"
}

configure_theme() {
    section "Tema"

    local pictures="$PICTURES_DIR"
    local wallpapers="$pictures/Wallpapers"
    local source_wall="$SHELL_DIR/assets/wallpaper.webp"
    local target_wall="$wallpapers/caelestia.webp"

    if ((DRY_RUN)); then
        print_cmd mkdir -p "$wallpapers"
        print_cmd cp "$source_wall" "$target_wall"
        print_cmd dbus-run-session -- caelestia scheme set -n caelestia
        print_cmd dbus-run-session -- caelestia wallpaper -f "$target_wall"
        generate_hypr_scheme
        return 0
    fi

    mkdir -p "$wallpapers" "$pictures/Screenshots" "$VIDEOS_DIR/Recordings"

    if command -v caelestia >/dev/null 2>&1; then
        info "aplicando esquema de cores caelestia"
        if ! dbus-run-session -- caelestia scheme set -n caelestia; then
            warn "não foi possível aplicar o esquema completo; o shell usará as cores padrão"
        fi

        if [[ -f "$source_wall" ]]; then
            cp -f "$source_wall" "$target_wall"
            info "aplicando wallpaper padrão"
            dbus-run-session -- caelestia wallpaper -f "$target_wall" || \
                warn "não foi possível definir o wallpaper padrão"
        fi

        generate_hypr_scheme
    else
        warn "comando caelestia não encontrado; pulando tema"
    fi

    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f >/dev/null 2>&1 || true
    fi
}

# ---------------------------------------------------------------------------
# System configuration
# ---------------------------------------------------------------------------

enable_service() {
    local unit=$1
    if systemctl list-unit-files "$unit" >/dev/null 2>&1; then
        sudo_run systemctl enable --now "$unit" || warn "não foi possível habilitar $unit"
    else
        warn "unidade $unit não encontrada"
    fi
}

configure_sudoers() {
    section "Permissões"

    if ((DRY_RUN)); then
        print_cmd "configurar sudoers para papirus-folders e políticas do Chromium"
        return 0
    fi

    if command -v papirus-folders >/dev/null 2>&1; then
        printf '%s ALL=(ALL) NOPASSWD: %s\n' "$USER_NAME" "$(command -v papirus-folders)" |
            install_root_file /etc/sudoers.d/caelestia-papirus 440
    fi

    local file=/etc/sudoers.d/caelestia-chromium
    {
        local dir
        for dir in /etc/chromium/policies/managed /etc/brave/policies/managed /etc/opt/chrome/policies/managed; do
            printf '%s ALL=(ALL) NOPASSWD: /usr/bin/mkdir -p %s\n' "$USER_NAME" "$dir"
            printf '%s ALL=(ALL) NOPASSWD: /usr/bin/tee %s/caelestia.json\n' "$USER_NAME" "$dir"
        done
    } | install_root_file "$file" 440

    local sudo_file
    for sudo_file in /etc/sudoers.d/caelestia-papirus "$file"; do
        if [[ -f "$sudo_file" ]]; then
            if ! sudo visudo -cf "$sudo_file" >/dev/null; then
                warn "validação de $sudo_file falhou"
            fi
        fi
    done
}

configure_greetd() {
    ((ENABLE_GREETD)) || { info "greetd desabilitado (--no-greetd)"; return 0; }

    section "Login (greetd + tuigreet)"

    if ((DRY_RUN)); then
        print_cmd "criar usuário greeter"
        print_cmd "escrever /etc/greetd/config.toml"
        print_cmd systemctl set-default graphical.target
        print_cmd systemctl enable greetd.service
        return 0
    fi

    getent group greeter >/dev/null 2>&1 || sudo groupadd -r greeter
    if ! id greeter >/dev/null 2>&1; then
        sudo useradd -r -g greeter -d /var/lib/greeter -s /usr/bin/nologin \
            -c "Greetd greeter" greeter
    fi
    sudo install -d -o greeter -g greeter /var/lib/greeter

    if [[ -f /etc/greetd/config.toml ]]; then
        sudo cp -a /etc/greetd/config.toml "/etc/greetd/config.toml.bak.$(date +%Y%m%d-%H%M%S)"
    fi

    install_root_file /etc/greetd/config.toml 644 <<'EOF'
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --remember-user-session --asterisks --cmd 'uwsm start -e -D Hyprland hyprland.desktop'"
user = "greeter"
EOF

    sudo systemctl enable greetd.service
    # greetd.service is wanted by graphical.target; make sure the machine
    # actually boots into it on a fresh, desktop-less installation.
    sudo systemctl set-default graphical.target

    # greetd takes over VT1; avoid a race with the default getty.
    if systemctl is-enabled getty@tty1.service >/dev/null 2>&1; then
        sudo systemctl disable getty@tty1.service || true
    fi
}

configure_system() {
    section "Serviços e integração"

    if ((DRY_RUN)); then
        print_cmd systemctl enable --now NetworkManager.service
        print_cmd systemctl enable --now bluetooth.service
        print_cmd systemctl enable --now power-profiles-daemon.service
        print_cmd systemctl --user enable --now pipewire.service pipewire-pulse.service wireplumber.service
        print_cmd systemctl --user enable --now ydotool.service
        print_cmd chsh -s /usr/bin/fish "$USER_NAME"
        print_cmd xdg-user-dirs-update
        return 0
    fi

    enable_service NetworkManager.service
    enable_service bluetooth.service
    enable_service power-profiles-daemon.service

    if ! systemctl --user enable --now pipewire.service pipewire-pulse.service wireplumber.service; then
        warn "não foi possível habilitar PipeWire como serviço de usuário; rode novamente após logar"
    fi

    # ydotool needs its daemon for the "paste latest clipboard" keybind.
    if [[ -f /usr/lib/systemd/user/ydotool.service ]]; then
        systemctl --user enable --now ydotool.service >/dev/null 2>&1 || \
            warn "não foi possível habilitar ydotool.service; rode 'systemctl --user enable --now ydotool' após logar"
    fi

    if [[ "$(getent passwd "$USER_NAME" | cut -d: -f7)" != "/usr/bin/fish" ]]; then
        info "definindo fish como shell padrão"
        sudo chsh -s /usr/bin/fish "$USER_NAME"
    fi

    command -v xdg-user-dirs-update >/dev/null 2>&1 && xdg-user-dirs-update || true
    mkdir -p "$PICTURES_DIR/Wallpapers" "$PICTURES_DIR/Screenshots" "$VIDEOS_DIR/Recordings"

    if command -v xdg-settings >/dev/null 2>&1; then
        xdg-settings set default-web-browser firefox.desktop 2>/dev/null || true
    fi
    if command -v xdg-mime >/dev/null 2>&1; then
        xdg-mime default thunar.desktop inode/directory 2>/dev/null || true
        xdg-mime default foot.desktop x-scheme-handler/terminal 2>/dev/null || true
    fi

    configure_greetd
}

# ---------------------------------------------------------------------------
# Update and finalization
# ---------------------------------------------------------------------------

maybe_pull() {
    ((UPDATE_MODE)) || return 0

    section "Atualização do repositório"

    if [[ -n "$(git -C "$REPO_ROOT" status --porcelain)" ]]; then
        warn "há alterações locais no repositório; não vou executar git pull"
        return 0
    fi

    local branch
    branch=$(git -C "$REPO_ROOT" branch --show-current)
    [[ -n "$branch" ]] || { warn "repositório em detached HEAD; pulando git pull"; return 0; }

    run git -C "$REPO_ROOT" pull --ff-only origin "$branch" || \
        warn "git pull falhou; continuando com o checkout atual"
}

finalize() {
    section "Concluído"

    cat <<EOF

Instalação finalizada.

  Repositório : $REPO_ROOT
  Log         : $LOG_FILE
  Backups     : $BACKUP_ROOT/<data-hora>
  Componentes : ${EXTRA_COMPONENTS[*]:-nenhum}
  Shell       : $([[ $USE_AUR_SHELL -eq 1 ]] && echo "AUR (caelestia-shell)" || echo "compilado de ./shell")
  Login       : $([[ $ENABLE_GREETD -eq 1 ]] && echo "greetd + tuigreet + uwsm" || echo "manual no TTY")

Próximos passos:
EOF

    if ((ENABLE_GREETD)); then
        printf '  1. Reinicie o sistema: sudo reboot\n'
        printf '  2. No tuigreet, escolha o seu usuário e faça login.\n'
    else
        printf '  1. Reinicie ou faça logout.\n'
        printf '  2. No TTY, rode: uwsm start -e -D Hyprland hyprland.desktop\n'
    fi
    printf '  3. O shell deve iniciar automaticamente com o Hyprland.\n'
    printf '  4. Personalize em ~/.config/caelestia/hypr-vars.lua e hypr-user.lua.\n\n'

    if ((!ASSUME_YES && !DRY_RUN)); then
        local answer
        read -r -p "Reiniciar agora? [s/N] " answer || answer=""
        case "$answer" in
            s|S|y|Y|sim|SIM) sudo systemctl reboot ;;
            *) info "ok, reinicie quando quiser" ;;
        esac
    fi
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

main() {
    parse_args "$@"
    preflight
    setup_logging
    bootstrap_base
    maybe_pull
    write_python_helper
    load_components
    select_components
    install_packages
    configure_sudoers
    build_shell
    deploy_dotfiles
    configure_theme
    configure_system
    finalize
}

main "$@"
