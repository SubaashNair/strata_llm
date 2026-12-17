#!/usr/bin/env bash
# Remove what strata_llm's installer added: the service, the commands, and the bar widget.
# Strata and the downloaded model (about 50 GB) stay unless you pass --purge.
set -euo pipefail

purge=0
for arg in "$@"; do
  case "$arg" in
    --purge) purge=1 ;;
    -h|--help) sed -n '2,3p' "$0" | sed 's/^# //'; exit 0 ;;
    *) echo "uninstall: unknown option $arg" >&2; exit 2 ;;
  esac
done

unit="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/strata-qwen4.service"
if [ -f "$unit" ]; then
  systemctl --user disable --now strata-qwen4.service >/dev/null 2>&1 || true
  rm -f "$unit"
  systemctl --user daemon-reload
  echo "removed strata-qwen4.service"
fi

for cmd in local-model claude-qwen; do
  if [ -f "$HOME/.local/bin/$cmd" ]; then rm -f "$HOME/.local/bin/$cmd"; echo "removed ~/.local/bin/$cmd"; fi
done

if [ -d "$HOME/.config/omarchy/plugins/noir.qwen" ]; then
  if command -v omarchy >/dev/null; then omarchy plugin remove noir.qwen --yes >/dev/null 2>&1 || true; fi
  rm -rf "$HOME/.config/omarchy/plugins/noir.qwen"
  echo "removed the bar widget"
fi

strata_dir="${XDG_DATA_HOME:-$HOME/.local/share}/strata"
if [ "$purge" = 1 ]; then
  size=$(du -sh "$strata_dir" 2>/dev/null | cut -f1 || echo "?")
  printf 'Delete Strata and every model it downloaded (%s in %s)? [y/N] ' "$size" "$strata_dir"
  read -r answer </dev/tty || answer=""
  case "$answer" in
    y|Y|yes|YES)
      rm -rf "$strata_dir" "${XDG_CONFIG_HOME:-$HOME/.config}/strata" "${XDG_STATE_HOME:-$HOME/.local/state}/strata"
      rm -f "$HOME/.local/bin/strata"
      echo "removed Strata and its models" ;;
    *) echo "kept Strata and its models" ;;
  esac
else
  echo "Strata and the model are still in $strata_dir (uninstall.sh --purge removes them)."
fi
