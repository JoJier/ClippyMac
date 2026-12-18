#!/bin/bash
set -euo pipefail
dir="${CLIPPY_MODEL_DIR:-$HOME/Library/Application Support/ClippyMate/Models}"
name=Qwen3-0.6B-Q4_K_M.gguf
hash=ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a
verify() { [[ $(shasum -a 256 < "$1" | cut -d ' ' -f 1) == "$hash" ]]; }
mkdir -p "$dir"
if [[ -f "$dir/$name" ]]; then
  if verify "$dir/$name"; then echo "Verified $dir/$name"; exit 0; fi
  echo "Existing model differs from release. Please move it aside first." >&2
  exit 1
fi
tmp=$(mktemp "$dir/.qwen.XXXXXX")
trap 'rm -f "$tmp"' EXIT
if [[ $# -eq 1 ]]; then
    cp "$1" "$tmp"
else
    curl --fail --location --retry 3 --proto '=https' --proto-redir '=https' \
        "https://huggingface.co/unsloth/Qwen3-0.6B-GGUF/resolve/main/$name" -o "$tmp"
fi
verify "$tmp" || { echo "Model SHA-256 verification failed" >&2; exit 1; }
mv -n "$tmp" "$dir/$name"
echo "Installed $dir/$name"
