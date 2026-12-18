# Strata on the XINGYAO 14

This Arch Linux laptop has an AMD Ryzen AI 9 H 365 with a Radeon 880M (`gfx1150`). The working setup serves **Qwen3.6-35B-A3B UD-Q4_K_XL** at **8,192 tokens** through Strata's HIP engine. The 22.9 GB GGUF is already downloaded under `/mnt/extra/strata/data/models/qwen36-UD-Q4_K_XL/`.

For a fresh Arch install, follow [Install Strata and download the model](#install-strata-and-download-the-model) first.

## Start and stop

Run from the regular Arch shell, including a Herdr pane with access to the GPU and model disk.

```sh
~/.local/bin/strata launch --backend amd --family qwen36 \
  --model UD-Q4_K_XL --context 8192 --vision off --parallel 1 \
  --data-dir /mnt/extra/strata/data --access local --no-tui --yes
```

Wait for `Ready: http://127.0.0.1:8080`. Subsequent starts reuse the GGUF. To preview the launch, append `--plan`. To replace a running Strata launch with different options, append `--restart`.

To save the launch as a preset, append `--save-preset qwen-local` when starting it. Once saved, use:

```sh
~/.local/bin/strata launch --preset qwen-local --no-tui
```

To stop the server and release its model memory:

```sh
~/.local/bin/strata launch --stop
```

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

`/v1/models` should report the model as `loaded` with `context_length: 8192`. The chat response contains the answer under `choices[0].message.content`.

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

## Install Strata and download the model

| Path | Role |
| --- | --- |
| `/usr/bin/strata` | System engine from the `strata-rocm` AUR package. Bare invocation enters the low-level generator and asks for token IDs. |
| `/usr/bin/strata-device` | GPU probe from the same package. `--list-devices` should show the Radeon 880M and `gfx1150`. |
| `~/.local/bin/strata` | Upstream Strata Terminal launcher. It downloads models, manages runtime components, and exposes `launch`. |

The verified engine was `strata-rocm 0.1.75.0-1`. The live process used a byte-identical registered copy and loaded HIP, hipBLAS and rocBLAS from `/opt/rocm/lib`. Use the per-user upstream launcher to keep the system AUR engine installed. The AUR `strata-terminal-bin` listing checked during setup declared a conflict with `strata-rocm`.

### 1. Install the AMD engine

On a fresh Arch install with `paru` available, install the [AUR ROCm engine](https://aur.archlinux.org/packages/strata-rocm) as your regular user. Its dependencies pull in the HIP runtime, hipBLAS and rocBLAS. The AUR build uses ROCm device detection to choose a GPU target.

```sh
paru -S strata-rocm
/usr/bin/strata-device --list-devices
```

Expect `AMD Radeon 880M Graphics` and `arch gfx1150`. If installation reports that it fell back to `gfx1100`, inspect the GPU from the regular host shell and rebuild for the 880M with `STRATA_HIP_ARCHS=gfx1150 paru -S --rebuild strata-rocm`. An isolated shell can hide `/dev/kfd` and the GPU render node even when the driver works on the host.

### 2. Prepare the model directory

Verify that `/mnt/extra` is a mounted filesystem before creating the model directory. See the [laptop disk layout](../README.md#1-启动与磁盘) for the Arch mount.

```sh
findmnt --mountpoint /mnt/extra &&
  mkdir -p /mnt/extra/strata/data &&
  test -w /mnt/extra/strata/data &&
  df -h /mnt/extra/strata/data
```

The directory must be writable by your login user. The first model requires about **22.9 GB** plus space for launcher and model preparation files. Check the actual destination and free space before downloading.

### 3. Install the Strata Terminal launcher

If `~/.local/bin/strata` is missing, install it from the [upstream release used for this setup](https://github.com/Niko1221/Strata/releases/tag/v0.2.28). The installer downloads the per-user launcher and its support files. The model download happens at the first launch.

```sh
strata_setup_dir=$(mktemp -d)
strata_release=https://github.com/Niko1221/Strata/releases/download/v0.2.28
curl -fsSL "$strata_release/install.sh" -o "$strata_setup_dir/install.sh" &&
  STRATA_FEED="$strata_release" STRATA_BIN_DIR="$HOME/.local/bin" \
  sh "$strata_setup_dir/install.sh"
```

### 4. Register the system ROCm engine

Run this after a fresh launcher install or when adopting a new AUR engine version. Stop serving first if a model is active.

```sh
strata_engine_dir=$(mktemp -d)
ln -s /usr/bin/strata "$strata_engine_dir/strata"
printf '%s\n' '{"backend":"hip","archs":["gfx1150"],"source":"arch-aur"}' \
  > "$strata_engine_dir/BUILD.json"
~/.local/bin/strata components add-build "$strata_engine_dir"
```

Registration selects the local build and copies the executable into the launcher's component store. A pacman upgrade alone updates the system executable. Run `~/.local/bin/strata components engines` to see the registered builds before switching or re-registering.

### 5. Preview the download, then launch

```sh
~/.local/bin/strata launch --backend amd --family qwen36 \
  --model UD-Q4_K_XL --context 8192 --vision off --parallel 1 \
  --data-dir /mnt/extra/strata/data --access local --no-tui --yes --plan
```

Check that the plan names **Qwen3.6-35B-A3B UD-Q4_K_XL** and places the download under `/mnt/extra/strata/data`. Remove `--plan` to download and start serving. If the download is interrupted, rerun with the same model and data directory so Strata can resume. When the server reports **Ready**, use the [API test](#test-without-an-agent) to check that the model loaded with 8,192 tokens before opening Pi.

## Check GPU activity and logs

```sh
/usr/bin/strata-device --list-devices
findmnt -T /mnt/extra/strata/data
cat /sys/class/drm/renderD128/device/gpu_busy_percent
tail -f ~/.local/state/strata/launch/ud-q4_k_xl-8k.engine.log
```

The warm server log reported all routed experts in GPU-accessible memory, which is shared system RAM on the 880M. The fans can ramp during long replies. One sustained run showed 97% GPU utilization at 68 °C, compared with 1% at 48 °C between requests. Fan noise depends on the workload and is insufficient for comparing Strata with Ollama or llama.cpp.
