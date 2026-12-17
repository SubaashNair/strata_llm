#!/usr/bin/env bash
# strata_llm: one command to run Qwen4-35B-A3B locally with Strata, on Linux with an NVIDIA GPU.
#
#   curl -fsSL https://raw.githubusercontent.com/SubaashNair/strata_llm/main/install.sh | bash
#
# It installs, skipping whatever is already there:
#   1. Strata, from its official signed release (github.com/Niko1221/Strata), into ~/.local/share/strata
#   2. the Qwen4-35B-A3B "Balanced" model through Strata's own installer (about 50 GB of downloads)
#   3. strata-qwen4.service, a systemd user service serving it on http://127.0.0.1:8081
#   4. the `local-model` and `claude-qwen` commands in ~/.local/bin
#   5. on Omarchy, the Qwen bar widget (one click starts the model)
#
# Options:
#   --check       only check this computer; change nothing
#   --yes         don't ask before the large download
#   --autostart   start Qwen at every login (default: start it from the widget or `local-model qwen4`)
#   --no-model    skip the model download (everything else is still set up)
#   --no-widget   don't install the bar widget
set -euo pipefail

REPO="SubaashNair/strata_llm"
BRANCH="${STRATA_LLM_BRANCH:-main}"
STRATA_INSTALLER="https://github.com/Niko1221/Strata/releases/latest/download/install.sh"
MODEL_ID="qwen4-35b-a3b-balanced"
NEED_DISK_GB=60
WIDGET_ID="noir.qwen"

check_only=0 assume_yes=0 autostart=0 want_model=1 want_widget=1
for arg in "$@"; do
  case "$arg" in
    --check) check_only=1 ;;
    --yes|-y) assume_yes=1 ;;
    --autostart) autostart=1 ;;
    --no-model) want_model=0 ;;
    --no-widget) want_widget=0 ;;
    -h|--help) sed -n '2,20p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "strata_llm: unknown option $arg (see --help)" >&2; exit 2 ;;
  esac
done

bold=$(printf '\033[1m'); dim=$(printf '\033[2m'); red=$(printf '\033[31m'); green=$(printf '\033[32m'); off=$(printf '\033[0m')
[ -t 1 ] || { bold=""; dim=""; red=""; green=""; off=""; }
step() { printf '\n%s==> %s%s\n' "$bold" "$*" "$off"; }
ok()   { printf '  %s✓%s %s\n' "$green" "$off" "$*"; }
note() { printf '  %s%s%s\n' "$dim" "$*" "$off"; }
warn() { printf '  %s!%s %s\n' "$red" "$off" "$*"; }
die()  { printf '\n%sstrata_llm: %s%s\n' "$red" "$*" "$off" >&2; exit 1; }

# Run as `curl | bash` there are no files beside this script: fetch the repository and run its copy.
here=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)
if [ -z "$here" ] || [ ! -f "$here/systemd/strata-qwen4.service.in" ]; then
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  echo "Fetching $REPO ..."
  curl -fsSL --connect-timeout 15 "https://github.com/$REPO/archive/refs/heads/$BRANCH.tar.gz" | tar xz -C "$tmp" --strip-components=1
  # stdin is the script itself under `curl | bash`; questions read the terminal instead.
  if [ -r /dev/tty ]; then bash "$tmp/install.sh" "$@" </dev/tty; else bash "$tmp/install.sh" "$@" </dev/null; fi
  exit $?
fi

export PATH="$HOME/.local/bin:$PATH"
confirm() {
  [ "$assume_yes" = 1 ] && return 0
  [ -r /dev/tty ] || die "$1 Run again with --yes to go ahead without a terminal."
  printf '\n%s [y/N] ' "$1"
  read -r answer </dev/tty || answer=""
  case "$answer" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# Replace a file only when it changes, keeping the old one as <file>.bak.
place() {  # place <source> <destination> <mode>
  local src=$1 dst=$2 mode=$3
  mkdir -p "$(dirname "$dst")"
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then ok "$dst (unchanged)"; return; fi
  [ -f "$dst" ] && cp -p "$dst" "$dst.bak" && note "kept the old one as $dst.bak"
  install -m "$mode" "$src" "$dst"
  ok "$dst"
}

# ---------------------------------------------------------------------------
step "Checking this computer"

[ "$(uname -s)-$(uname -m)" = "Linux-x86_64" ] || die "this needs Linux on x86_64 (found $(uname -s) $(uname -m))."
ok "Linux x86_64"

command -v systemctl >/dev/null && systemctl --user show-environment >/dev/null 2>&1 \
  || die "no systemd user session; the model runs as a systemd user service."
ok "systemd user session"

for tool in curl tar sha256sum python3; do
  command -v "$tool" >/dev/null || die "$tool is missing; install it and run this again."
done
ok "curl, tar, sha256sum, python3"

if command -v nvidia-smi >/dev/null && gpu=$(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader,nounits 2>/dev/null | head -1) && [ -n "$gpu" ]; then
  vram_mib=${gpu##*, }
  ok "GPU: ${gpu%, *} ($((vram_mib / 1024)) GB)"
  [ "$vram_mib" -ge 11000 ] || warn "Qwen4-35B-A3B Balanced was tuned on a 12 GB card; with less VRAM Strata keeps more in RAM and runs slower."
else
  die "no NVIDIA GPU with a working driver (nvidia-smi). Install the NVIDIA driver first."
fi

ram_gb=$(awk '/MemTotal/ {printf "%d", $2 / 1048576}' /proc/meminfo)
if [ "$ram_gb" -ge 48 ]; then ok "RAM: $ram_gb GB"; else warn "RAM: $ram_gb GB. 64 GB is comfortable; with less the model may load slowly or not at all."; fi

data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/strata"
mkdir -p "$(dirname "$data_dir")"
free_gb=$(df -Pk "$(dirname "$data_dir")" | awk 'NR==2 {printf "%d", $4 / 1048576}')
model_present=0
if command -v strata >/dev/null && strata models list --json 2>/dev/null | python3 -c '
import sys, json
d = json.load(sys.stdin)
sys.exit(0 if any(m.get("id") == sys.argv[1] and m.get("component_status") == "present" for m in d.get("models", [])) else 1)' "$MODEL_ID"; then
  model_present=1
fi
if [ "$model_present" = 1 ]; then
  ok "Qwen4-35B-A3B is already installed"
elif [ "$want_model" = 1 ]; then
  if [ "$free_gb" -ge "$NEED_DISK_GB" ]; then ok "free disk: $free_gb GB"
  else die "the model needs about $NEED_DISK_GB GB free in $(dirname "$data_dir"); there are $free_gb GB."; fi
fi

if command -v strata >/dev/null; then ok "Strata $(strata --version 2>/dev/null | head -1 | awk '{print $2}') is installed"; else note "Strata will be installed"; fi
command -v claude >/dev/null && ok "Claude Code found (for claude-qwen)" || note "Claude Code isn't installed; claude-qwen needs it (https://claude.com/claude-code)."
is_omarchy=0
command -v omarchy >/dev/null && [ -d "$HOME/.config/omarchy" ] && is_omarchy=1
[ "$is_omarchy" = 1 ] && ok "Omarchy found (bar widget)" || note "not Omarchy: the bar widget is skipped"

if [ "$check_only" = 1 ]; then
  echo; echo "${green}This computer can run it.${off} Run without --check to install."
  exit 0
fi

# ---------------------------------------------------------------------------
step "Strata"
if command -v strata >/dev/null; then
  ok "already installed: $(command -v strata)"
else
  tmp_strata=$(mktemp -d)
  curl -fsSL --connect-timeout 15 --max-time 120 "$STRATA_INSTALLER" -o "$tmp_strata/install.sh"
  # Strata's installer checks the archive's SHA-256 and the release's signed feed before it keeps anything.
  sh "$tmp_strata/install.sh"
  rm -rf "$tmp_strata"
  command -v strata >/dev/null || die "Strata's installer finished but there's no strata command in ~/.local/bin."
  ok "installed $(command -v strata)"
fi

# ---------------------------------------------------------------------------
step "Qwen4-35B-A3B Balanced"
if [ "$model_present" = 1 ]; then
  ok "already installed"
elif [ "$want_model" = 0 ]; then
  note "skipped (--no-model)"
else
  confirm "Download and set up Qwen4-35B-A3B (about 50 GB; this takes a while)?" || die "stopped before the download. Nothing else was changed after Strata."
  # Strata's own unattended setup: engine for this GPU, model files, and the run config, without starting it.
  strata install --family qwen4-35b-a3b --model Balanced --context 65536 --kv int8 \
    --thinking on --effort high --no-browser --yes --no-start
fi

profile=$(strata models list --json 2>/dev/null | python3 -c '
import sys, json
d = json.load(sys.stdin)
for m in d.get("models", []):
    if m.get("id") == sys.argv[1]:
        print(m.get("source_config", "")); break' "$MODEL_ID" || true)
if [ -z "$profile" ] || [ ! -f "$profile" ]; then
  if [ "$want_model" = 0 ]; then
    profile="${data_dir}/install/strata-$MODEL_ID.json"
    note "the service will use $profile once the model is installed"
  else
    die "Strata didn't report a run config for $MODEL_ID. See: strata models list"
  fi
else
  ok "run config: $profile"
fi

# ---------------------------------------------------------------------------
step "Service"
unit_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
unit_tmp=$(mktemp)
# Paths under the home folder are written with systemd's %h, as a hand-written unit would be.
sed "s|@PROFILE@|${profile/#$HOME\//%h/}|" "$here/systemd/strata-qwen4.service.in" > "$unit_tmp"
place "$unit_tmp" "$unit_dir/strata-qwen4.service" 644
rm -f "$unit_tmp"
systemctl --user daemon-reload
if [ "$autostart" = 1 ]; then
  systemctl --user enable strata-qwen4.service >/dev/null 2>&1 && ok "starts at every login (--autostart)"
else
  note "doesn't start at login; start it from the bar widget or with: local-model qwen4"
fi

# ---------------------------------------------------------------------------
step "Commands"
place "$here/bin/local-model" "$HOME/.local/bin/local-model" 755
place "$here/bin/claude-qwen" "$HOME/.local/bin/claude-qwen" 755

# ---------------------------------------------------------------------------
step "Bar widget"
if [ "$want_widget" = 0 ]; then
  note "skipped (--no-widget)"
elif [ "$is_omarchy" = 0 ]; then
  note "skipped (not Omarchy)"
else
  dest="$HOME/.config/omarchy/plugins/$WIDGET_ID"
  if [ -d "$dest" ] && diff -rq -x __pycache__ "$here/widget/$WIDGET_ID" "$dest" >/dev/null 2>&1; then
    ok "$dest (unchanged)"
  else
    if [ -d "$dest" ]; then rm -rf "$dest.bak"; mv "$dest" "$dest.bak"; note "kept the old one as $dest.bak"; fi
    mkdir -p "$(dirname "$dest")"
    cp -r "$here/widget/$WIDGET_ID" "$dest"
    ok "$dest"
  fi
  omarchy plugin validate "$dest" >/dev/null && ok "valid"
  if grep -q "\"$WIDGET_ID\"" "$HOME/.config/omarchy/shell.json" 2>/dev/null; then
    ok "already on the bar"
  else
    omarchy bar put "$WIDGET_ID" --section right >/dev/null && ok "added to the right of the bar"
  fi
fi

# ---------------------------------------------------------------------------
echo
echo "${green}${bold}Done.${off}"
if [ "$is_omarchy" = 1 ] && [ "$want_widget" = 1 ]; then
  echo "  Click the robot in the bar to start Qwen; it says when it's ready."
fi
echo "  From a terminal:  local-model qwen4     start it (local-model stop, local-model status)"
echo "                    claude-qwen           Claude Code on the local model"
echo "  API:              http://127.0.0.1:8081/v1   (OpenAI and Anthropic compatible; model $MODEL_ID)"
