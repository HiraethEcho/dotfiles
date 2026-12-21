# Strata on the XINGYAO 14

Arch Linux · Ryzen AI 9 H 365 · Radeon 880M (`gfx1150`) · Qwen3.6-35B-A3B UD-Q4_K_XL and Qwen4-35B-A3B UD-IQ3_XXS.

To run the same GGUF without Strata, see [llama.cpp benchmarks and launch commands](benchmarks.md).

## Start and stop

For a new installation, see [Arch setup](#arch-setup). Choose one saved preset from a host shell:

```sh
# Qwen4, locally compiled HIP engine, 32K
strata launch --preset 'UD-IQ3_XXS 32K' --no-tui

# Qwen3.6, AUR HIP engine, 8K
strata launch --preset qwen --no-tui
```

Open [Strata chat](http://127.0.0.1:8080/) once ready. Stop any other server on port 8080 first. Use `strata launch` for the interactive menu.

```sh
strata launch --list-presets
strata launch --status
strata launch --stop
```

A successful `--plan` confirms model discovery, not memory fit. To start Qwen3.6 without a preset for the 8K Pi example below:

```sh
strata launch --backend amd --family qwen36 --model UD-Q4_K_XL \
  --context 8192 --vision off --parallel 1 --access local --no-tui
```

Append `--plan` to preview either launch without changes. Append `--save-preset qwen-8k` to the 8K launch to save it separately. After that, use `strata launch --preset qwen-8k --no-tui`.

## Test without an agent

Open [Strata chat](http://127.0.0.1:8080/) and ask “What is 17 × 23?” The expected answer is **391**. The browser tab at this URL should be titled **Strata**.

From a shell, check readiness and send a simple chat request:

```sh
curl -fsS http://127.0.0.1:8080/v1/models

curl -fsS http://127.0.0.1:8080/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{
    "model": "qwen3.6-35b-a3b-ud-q4_k_xl",
    "messages": [{"role": "user", "content": "What is 17 times 23? Answer briefly."}],
    "max_tokens": 256
  }'
```

`/v1/models` should report the model as `loaded` with the active context length (`8192` for the 8K command). The chat response contains the answer under `choices[0].message.content`.

## Use with Pi

The `strata` provider lives in `~/.pi/agent/models.json`. Pi's defaults are controlled separately by `~/.pi/agent/settings.json`. With the server running, select the model with `/model` inside Pi or start a session explicitly:

```sh
pi --provider strata --model qwen3.6-35b-a3b-ud-q4_k_xl
```

To rebuild the provider entry, merge the following into `models.json`. Open a new Pi session after editing.

```json
{
  "providers": {
    "strata": {
      "baseUrl": "http://127.0.0.1:8080/v1",
      "api": "openai-completions",
      "apiKey": "strata-local",
      "compat": {
        "supportsDeveloperRole": false,
        "supportsReasoningEffort": false
      },
      "models": [{
        "id": "qwen3.6-35b-a3b-ud-q4_k_xl",
        "name": "Qwen3.6-35B-A3B UD-Q4_K_XL (Strata)",
        "reasoning": true,
        "input": ["text"],
        "contextWindow": 8192,
        "maxTokens": 1024,
        "cost": {"input": 0, "output": 0, "cacheRead": 0, "cacheWrite": 0}
      }]
    }
  }
}
```

`strata-local` is a placeholder for this unauthenticated loopback server. `~/.local/bin/strata connect pi --write` writes both the provider and Pi's default settings, so use the manual merge when keeping the existing defaults.

If Pi reports `request exceeds the context window`, check the actual server limit with `/v1/models`. Pi's `contextWindow` must match. The original 4K launch rejected a 5,177-token Pi prompt. The 8K launch accepted a 5,214-token API test. If an 8K session fills up, start a fresh Pi session or reduce the history and tool output.

## Arch setup

Install [Strata Terminal](https://github.com/Niko1221/Strata#readme) with the upstream Linux installer. Install the [ROCm engine](https://aur.archlinux.org/packages/strata-engine-rocm) through the AUR as your regular user:

```sh
paru -S strata-engine-rocm
```

The launcher is `~/.local/bin/strata`. The package provides the engine and its component manifest under `/usr/lib/strata/components/engine/`. Do **not** run the legacy `setup-strata.sh`: it targets a different package layout and writes Pi defaults. No manual engine registration or copied binary is needed.

### Select the system engine

Use the default per-user component directory. Link only `engine/` to the AUR package so `.updates/` and `shapes/` stay writable. On first setup, check that `engine/` does not already exist:

```sh
mkdir -p ~/.local/share/strata/components
ln -sT /usr/lib/strata/components/engine ~/.local/share/strata/components/engine
```

`~/.config/zsh/dev.zsh` uses `unset STRATA_COMPONENTS_DIR` to clear the old system-wide path. Verify discovery in a host shell:

```sh
source ~/.config/zsh/dev.zsh
strata --version
strata components engine
strata components engines
~/.local/share/strata/components/engine/*-hip/strata-device --list-devices
```

Expect `~/.local/share/strata/components` as the component folder, HIP and Radeon 880M (`gfx1150`). Qwen3.6 uses the linked engine. Qwen4-35B-A3B needs a separate `q4_lite` component; the link does not provide it. Check `strata launch --preset 'UD-IQ3_XXS 32K' --plan` before downloading.

Discovery check: Terminal 0.2.36, AUR package 0.2.28-1, HIP engine 0.1.75.0. These version numbers refer to different components. Update the engine with the AUR package, not `strata update`. The upstream feed can report no prebuilt Ryzen AI 300 engine even when the local HIP engine is available. Do not run the launcher with sudo.

### Local Qwen4 engine on gfx1150

Terminal v0.2.36 found no compatible Qwen4 engine in the feed. The installed text-only build is `0.1.87` under `~/.local/share/strata/components/shapes/q4_lite/engine/0.1.87-linux-x86_64-hip/`. It uses system ROCm and does not depend on the build cache after installation. The AUR engine remains separate. A message about **no newer engine** is fine if Strata says it uses the installed engine.

Verified `UD-IQ3_XXS 32K` with MTP: `/v1/models` reported `qwen4-35b-a3b-ud-iq3_xxs` loaded at 32768 tokens. Chat returned `391` for `17 × 23`. Use that model ID instead of the Qwen3.6 ID in the API example. Log: `~/.local/state/strata/launch/ud-iq3_xxs-32k.engine.log`.

Build notes: `/mnt/extra/cache/strata-src` is [v0.2.36](https://github.com/Niko1221/Strata/tree/v0.2.36) at `498e83443241`. On this Arch system without hipBLASLt, wrap **only** the `if (try_hipblaslt_bf16_out(...)) return true;` call in `engine/src/prefill/gemm.cu` inside `#if defined(STRATA_HIPBLASLT_AVAILABLE)` and `#endif`. Leave the hipBLAS fallback outside the guard.

```sh
cd /mnt/extra/cache/strata-src && cmake -S engine -B build-q4-lite -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DSTRATA_GEOMETRY=q4_lite \
  -DSTRATA_ENABLE_CUDA=OFF -DSTRATA_ENABLE_HIP=ON \
  -DCMAKE_HIP_ARCHITECTURES=gfx1150 -DCMAKE_HIP_COMPILER=/opt/rocm/llvm/bin/clang++ \
  -DCMAKE_PREFIX_PATH=/opt/rocm -DCMAKE_DISABLE_FIND_PACKAGE_hipblaslt=ON \
  -DCMAKE_SKIP_RPATH=ON -DSTRATA_BUILD_TESTS=OFF &&
  cmake --build build-q4-lite --target strata strata-device -j 6
```

Compilation alone does not register a component. The verified staging copy in `build-q4-lite/q4-component/` contains `strata`, `strata-device` and `engine-component.json`. For a rebuild, regenerate file sizes and SHA-256 hashes from the final binaries. Use the AUR manifest layout with `id` and `name` set to `strata-q4-lite`, `shape` set to `q4_lite`, and the features from `package_engine.capability_words('q4_lite', 'hip')`. Verify with `engine_component.verify(engine_component.read_manifest_any(folder), full=True)` before installing. Never copy the standard Qwen3.6 engine into this directory.

### Model storage

The `data_dir` setting in `~/.config/strata/settings.json` points to `/mnt/extra/models/strata`. It is separate from the engine directory. Keep both subdirectories together:

- `models/qwen36-UD-Q4_K_XL/` — 22.9 GB GGUF and download marker.
- `packs/qwen36-ud-q4_k_xl/tokenizer/` — vocabulary, tokenization rules and chat template used by the server.

On a fresh install, verify the mount before creating the directory:

```sh
findmnt --mountpoint /mnt/extra &&
  mkdir -p /mnt/extra/models/strata &&
  test -w /mnt/extra/models/strata &&
  df -h /mnt/extra/models/strata
```

Append `--data-dir /mnt/extra/models/strata --plan` to the [8K command](#start-and-stop). Check the model and download size. Remove only `--plan` to start. Allow room for the GGUF and preparation files. The existing installation finds the model without a download.

## Check GPU activity and logs

```sh
findmnt -T /mnt/extra/models/strata
cat /sys/class/drm/renderD128/device/gpu_busy_percent
strata logs --follow
```

The warm server log reported all routed experts in GPU-accessible memory, which is shared system RAM on the 880M. The fans can ramp during long replies. One sustained run showed 97% GPU utilization at 68 °C, compared with 1% at 48 °C between requests. Fan noise depends on the workload and is insufficient for comparing Strata with Ollama or llama.cpp.
