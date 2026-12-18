#!/usr/bin/env bash
set -euo pipefail

model_dir=/mnt/extra/strata/data
launcher="$HOME/.local/bin/strata"
release=https://github.com/Niko1221/Strata/releases/download/v0.2.28

devices=$(/usr/bin/strata-device --list-devices)
printf '%s\n' "$devices"
if [[ "$devices" != *gfx1150* || ! -w "$model_dir" ]]; then
    printf 'Requires a visible gfx1150 GPU and write access to %s.\n' "$model_dir" >&2
    exit 1
fi

stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
if [[ ! -x "$launcher" ]]; then
    curl -fsSL "$release/install.sh" -o "$stage/install.sh"
    STRATA_FEED="$release" STRATA_BIN_DIR="$HOME/.local/bin" sh "$stage/install.sh"
fi

engine_version=$(/usr/bin/strata --version)
engine_name="${engine_version#strata }-linux-x86_64-hip-local"
installed_engines=$("$launcher" components engines --output json)
if [[ "$installed_engines" != *"\"$engine_name\""* ]]; then
    mkdir "$stage/engine"
    ln -s /usr/bin/strata "$stage/engine/strata"
    printf '%s\n' '{"backend":"hip","archs":["gfx1150"],"source":"arch-aur"}' > "$stage/engine/BUILD.json"
    "$launcher" components add-build "$stage/engine"
fi
"$launcher" components use "$engine_name"

"$launcher" launch --backend amd --family qwen36 --model UD-Q4_K_XL \
    --context 4096 --vision off --parallel 1 --data-dir "$model_dir" \
    --access local --no-tui --yes
"$launcher" connect pi --write
