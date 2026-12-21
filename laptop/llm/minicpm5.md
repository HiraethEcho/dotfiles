# MiniCPM5 on the XINGYAO 14

Use OpenBMB’s [MiniCPM5-15B-A2.5B Q8_0 GGUF](https://huggingface.co/openbmb/MiniCPM5-15B-A2.5B-GGUF) for math with thinking enabled. The optional [DSpark draft model](https://huggingface.co/openbmb/MiniCPM5-15B-A2.5B-DSpark-GGUF) proposes tokens for the main model to verify. Both files are already linked under `/mnt/extra/models/gguf` on this laptop. For a fresh Arch installation, start with [installation](#installation).

See [benchmarks and launch commands](benchmarks.md) for fast 1B chat and the 15B CPU + DSpark setup. The 128K example below is a separate long-context configuration.

## Run locally

Run in a host terminal with access to the Radeon 880M. Start with one conversation and a 128K context. This is a tuning target for the 32 GB laptop. If loading fails, try `-c 65536`.

```sh
cd /mnt/extra/models/gguf && llama-server \
  -m MiniCPM5-15B-A2.5B-Q8_0.gguf -a MiniCPM5 \
  -md MiniCPM5-15B-A2.5B-DSpark.gguf \
  --spec-type draft-dspark --spec-draft-n-max 3 -ngld 99 \
  -ngl 99 -fa on -c 131072 -np 1 \
  -ctk q8_0 -ctv q8_0 \
  --jinja --reasoning on --reasoning-budget -1 --predict -1 \
  --temp 1.0 --top-p 0.95 --min-p 0 \
  --offline --host 127.0.0.1 --port 8080
```

**Without DSpark**, remove the two lines starting with `-md` and `--spec-type`. Use this baseline to compare generation speed or troubleshoot startup. For CPU inference, also replace `-ngl 99 -fa on` with `--device none -ngl 0 -t 10`.

Check readiness from another terminal.

```sh
curl -fsS http://127.0.0.1:8080/health
```

Once it returns `{"status":"ok"}`, open [the local chat](http://127.0.0.1:8080/) and try “Prove that every finite integral domain is a field.” The OpenAI-compatible API base is `http://127.0.0.1:8080/v1`, with model name `MiniCPM5`. Stop the server with Ctrl+C before switching configurations.

## Installation

The current installation uses `llama.cpp-rocm-bin b13146-1`. The instructions below describe the earlier Vulkan alternative (`llama.cpp-vulkan-bin b13146-1`), Mesa RADV and the Hugging Face CLI. The two llama.cpp packages conflict; skip the Vulkan installation if keeping ROCm. With [paru](https://github.com/Morganamilo/paru) installed, run the following as your regular user. Review the AUR build instructions before accepting.

```sh
sudo pacman -Syu --needed vulkan-radeon vulkan-tools python-huggingface-hub
paru -S --needed llama.cpp-vulkan-bin
vulkaninfo --summary
llama-server --version
llama-server --list-devices
llama-server --help | grep draft-dspark
```

Check that llama.cpp lists the 880M and that the help includes `draft-dspark`. If the device list is empty, check `ls -l /dev/dri` on the host and verify that Vulkan detects the GPU. An isolated shell may lack GPU access.

## Download and link the weights

Check that the extra partition is mounted and writable before downloading. Allow space for 16.84 GB of weights plus temporary cache files.

```sh
findmnt --mountpoint /mnt/extra
df -h /mnt/extra
```

The following Bash/Zsh function pins the revisions already cached on this machine. It downloads one file per repository and creates a stable symlink. It leaves existing links in place. Skip the second call for the main model alone.

```sh
fetch_minicpm5() {
  local repo="$1" rev="$2" file="$3" hub=/mnt/extra/hf/hub target link
  mountpoint -q /mnt/extra || return 1
  mkdir -p "$hub" /mnt/extra/models/gguf || return 1
  target="$hub/models--openbmb--$repo/snapshots/$rev/$file"
  link="/mnt/extra/models/gguf/$file"
  if [ ! -s "$target" ]; then
    HF_HOME=/mnt/extra/hf hf download "openbmb/$repo" "$file" \
      --revision "$rev" --cache-dir "$hub" || return 1
  fi
  [ -s "$target" ] || return 1
  if [ ! -e "$link" ] && [ ! -L "$link" ]; then
    ln -s "$target" "$link" || return 1
  fi
  [ "$link" -ef "$target" ] || { echo "Check existing link: $link" >&2; return 1; }
  ls -lhL "$link"
}

fetch_minicpm5 MiniCPM5-15B-A2.5B-GGUF \
  9f0e57b2c67d789c4d746ea10090653fa37886c9 MiniCPM5-15B-A2.5B-Q8_0.gguf
fetch_minicpm5 MiniCPM5-15B-A2.5B-DSpark-GGUF \
  fbb7871fae0a29ca526185497e6aafe15e024e99 MiniCPM5-15B-A2.5B-DSpark.gguf
```

Keep the corresponding Hugging Face snapshots and blobs when pruning the cache. The links depend on them. Return to [Run locally](#run-locally).

## Long proofs and troubleshooting

- **Answer cut short.** The prompt, chat history, thinking and final answer share the 131,072-token window. The two `-1` settings remove the server’s thinking and prediction caps. Check the WebUI or API output limit separately. If thinking consumes the window, try `--reasoning-budget 98304` in a fresh chat with a short prompt to leave space for the proof.
- **Slower generation.** Attention reads more cached data as the conversation grows. Compare tokens per second at similar occupied context lengths with and without DSpark. Three draft tokens are a starting point. Try two if acceptance is low.
- **Memory pressure.** The 24 GiB GTT shares physical RAM with the CPU. Check `free -h` and `vmstat 1` for sustained swapping. At 128K the estimated main-model KV cache is 1.86 GiB with Q8_0 or 3.50 GiB with FP16, excluding weights, draft state and work buffers. To test higher cache precision, use `-ctk f16 -ctv f16`. The main weights stay Q8_0.
- **DFlash warning.** During memory fitting, `dflash requires ctx_other to be set` can appear before the draft model has access to the main context. Check the health endpoint and subsequent logs. If startup fails, retry without DSpark and check for allocation errors.

See the [OpenBMB sampling guidance](https://huggingface.co/openbmb/MiniCPM5-15B-A2.5B#quickstart) and [llama-server options](https://github.com/ggml-org/llama.cpp/tree/master/tools/server).
