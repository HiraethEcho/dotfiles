# Local LLM benchmarks and launch commands — XINGYAO 14

Arch Linux · Ryzen AI 9 H 365 · Radeon 880M (`gfx1150`) · 32 GB shared RAM. llama.cpp `b13146` (`ade310008`), `llama.cpp-rocm-bin b13146-1`, system ROCm 10.2. Earlier Vulkan results used `llama.cpp-vulkan-bin b13146-1` and RADV.

**For more than 50 generated tokens/s, use MiniCPM5-1B on six CPU threads.** For the 15B proof prompt, run both the main model and DSpark on CPU. Qwen benefits more from ROCm when reading prompts than when generating answers.

## Launch one model

Run one block in a host terminal. Use [the WebUI](http://127.0.0.1:8080/) or `http://127.0.0.1:8080/v1` for OpenAI-compatible clients. Stop the foreground server with Ctrl+C before switching. Check `strata launch --status` first: Strata also uses port 8080.

These are 8K, single-user starting points. The 15B server ran with these inference settings. The other three use short `llama-bench` results, not verified 8K chat sessions. Model loading, chat templates and long conversations can change performance.

### MiniCPM5-1B Q8_0 — fast chat

```sh
llama-server -m /mnt/extra/models/gguf/MiniCPM5-1B-Q8_0.gguf \
  -a MiniCPM5-1B --device none -ngl 0 -t 6 -fa off \
  -c 8192 -np 1 --jinja --offline --host 127.0.0.1 --port 8080
```

For faster prompt processing on ROCm, replace `--device none -ngl 0 -t 6 -fa off` with `-ngl 99 -t 8 -fa on`.

### MiniCPM5-15B-A2.5B Q8_0 — CPU with DSpark

```sh
cd /mnt/extra/models/gguf && llama-server \
  -m MiniCPM5-15B-A2.5B-Q8_0.gguf -a MiniCPM5-15B \
  --device none -ngl 0 -t 8 -fa on \
  -md MiniCPM5-15B-A2.5B-DSpark.gguf -devd none -ngld 0 -td 8 \
  --spec-type draft-dspark --spec-draft-n-max 3 \
  -ctk q8_0 -ctv q8_0 -c 8192 -np 1 \
  --jinja --offline --host 127.0.0.1 --port 8080
```

For ordinary decoding, omit the two lines starting with `-md` and `--spec-type`. For full ROCm, replace `--device none -ngl 0 -t 8` with `-ngl 99 -t 10`. If using DSpark on ROCm, replace `-devd none -ngld 0 -td 8` with `-ngld 99` too. See [MiniCPM5 downloads and long-context settings](minicpm5.md).

### MathSmith-HC-Qwen3-8B ShortCoT Q8_0 — CPU

```sh
llama-server \
  -m /mnt/extra/models/gguf/MathSmith-HC-Qwen3-8B-Qwen2_5-32B-ShortCoT.Q8_0.gguf \
  -a MathSmith-8B --device none -ngl 0 -t 6 -fa off \
  -c 8192 -np 1 --jinja --offline --host 127.0.0.1 --port 8080
```

### Qwen3.6-35B-A3B UD-Q4_K_XL — ROCm

Reuse the [Strata](strata.md) GGUF directly. No import or second copy is necessary. Leave other large models unloaded: the file alone is 21.27 GiB.

```sh
llama-server \
  -m /mnt/extra/models/strata/models/qwen36-UD-Q4_K_XL/Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf \
  -a Qwen3.6-35B-A3B -ngl 99 -t 6 -fa on \
  -c 8192 -np 1 --jinja --offline --host 127.0.0.1 --port 8080
```

For CPU fallback, use `--device none -ngl 0 -t 6 -fa off` instead of `-ngl 99 -t 6 -fa on`.

## CPU vs ROCm results

`pp512` measures reading a 512-token prompt. `tg256` measures generating 256 tokens separately. Both columns use tokens/s. Each row shows the best generation setting tested for that backend **and its matching prompt rate**, not independent peaks. FA = Flash Attention. The CPU rows use `-ngl 0` even when the build prints `ROCm` in the backend column.

| Model | Backend | Threads | FA | pp512 | tg256 (mean ± SD) | Repeats |
|---|---|---:|---|---:|---:|---:|
| MiniCPM5-1B | CPU | 6 | off | 2118.51 | 76.48 ± 1.17 | 3 |
| MiniCPM5-1B | ROCm | 8 | on | 2887.12 | 60.62 ± 4.40 | 3 |
| MathSmith-8B | CPU | 6 | off | 270.59 | 8.38 ± 0.14 | 3 |
| MathSmith-8B | ROCm | 6 | off | 317.12 | 8.17 ± 0.10 | 3 |
| MiniCPM5-15B | CPU | 8 | auto | 296.48 | 24.94 ± 0.09 | 5 |
| MiniCPM5-15B | ROCm | 8 | auto | 416.50 | 18.68 ± 1.00 | 3 |
| MiniCPM5-15B | ROCm, 15 GPU layers | 6 | auto | 320.60 | 22.58 ± 0.03 | 3 |
| Qwen3.6-35B | CPU | 6 | off | 250.53 | 17.63 ± 0.30 | 3 |
| Qwen3.6-35B | ROCm | 6 | on | 365.67 | 18.14 ± 0.68 | 5 |

Qwen's first ROCm run gave 20.37 ± 6.74 tok/s. The table uses the less variable five-run repeat. Treat the CPU/GPU generation gap as small. The earlier Strata result (13.7 tok/s for just 10 tokens) is not a controlled comparison.

Earlier Vulkan runs: MiniCPM5-1B reached 36.09 ± 2.51 tok/s. MiniCPM5-15B reached 26.62 ± 3.72 at full offload and 26.51 ± 0.51 with 25 layers on GPU. These were separate sessions, not simultaneous comparisons under identical power and thermal conditions.

## Reproduce the benchmark

Check `free -h`, `ollama ps` and `strata launch --status` before loading large files. Close other inference workloads first. Run one benchmark at a time. Set these paths in the same shell:

```sh
gguf=/mnt/extra/models/gguf
small="$gguf/MiniCPM5-1B-Q8_0.gguf"
math="$gguf/MathSmith-HC-Qwen3-8B-Qwen2_5-32B-ShortCoT.Q8_0.gguf"
moe="$gguf/MiniCPM5-15B-A2.5B-Q8_0.gguf"
qwen=/mnt/extra/models/strata/models/qwen36-UD-Q4_K_XL/Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf
llama-bench --list-devices
```

CPU vs full offload, six vs eight threads, Flash Attention off vs on. Set `model` to one of `"$small"`, `"$math"` or `"$qwen"`:

```sh
model="$small"
llama-bench -m "$model" -ngl 0,99 -t 6,8 -fa 0,1 -p 512 -n 256 -r 3
```

Qwen confirmation and MiniCPM5-15B tests:

```sh
llama-bench -m "$qwen" -ngl 99 -t 6 -fa 1 -p 512 -n 256 -r 5
llama-bench -m "$moe" -ngl 0 -t 8 -p 512 -n 256 -r 5
llama-bench -m "$moe" -ngl 99 -t 10 -fa 0,1 -p 512 -n 256 -r 5
llama-bench -m "$moe" -ngl 10,15,20,25,30,99 -t 6 -p 512 -n 256 -r 3
llama-bench -m "$moe" -ngl 99 -ncmoe 0,99 -t 8 -p 512 -n 256 -r 3
```

## DSpark on MiniCPM5-15B

Use `llama-server`, not `llama-bench`, for speculative decoding on this build. These are raw `/completion` results for one proof prompt, not chat speed or a test of mathematical correctness. Each configuration used a 64-token warmup and one 512-token measurement, with Q8_0 weights, Q8_0 KV cache, FA on and up to three draft tokens.

| Main and draft placement | Normal tok/s | DSpark tok/s | Draft acceptance |
|---|---:|---:|---:|
| CPU, 8 threads (ROCm package) | 22.78 | 31.97 | 87.23% |
| ROCm, full offload | 23.46 | 16.62 | 69.98% |
| ROCm, 15 main layers on GPU, GPU draft | 19.64 | 17.54 | 72.46% |
| CPU, 8 threads (earlier Vulkan package) | 23.84 | 32.61 | 87.23% |
| Vulkan, full offload | 19.06 | 26.86 | 85.15% |

On Vulkan, three draft tokens beat one, two, four and five for this prompt. A Chinese history prompt accepted only 20% of draft tokens and slowed from 20.48 to 12.52 tok/s. Test the actual workload before enabling DSpark by default.

With synthetic reference notes before the proof prompt, Vulkan normal vs DSpark measured 13.85 vs 17.17 tok/s at 32,768 input tokens and 11.08 vs 7.12 at 65,536. Both 64K responses began repeating format markers. Occupied tokens matter; setting a large `-c` alone does not reproduce this test.

### Reproduce the short proof request

Start the 15B server above. In another terminal, run:

```sh
python - <<'PY'
import json
from urllib.request import Request, urlopen

for n, prompt in [
    (64, 'Briefly describe a tree.'),
    (512, 'Write a detailed mathematical proof that there are infinitely many prime numbers. Explain every step carefully.'),
]:
    data = dict(prompt=prompt, n_predict=n, temperature=0, seed=42,
                ignore_eos=True, cache_prompt=False, stream=False)
    req = Request('http://127.0.0.1:8080/completion', json.dumps(data).encode(),
                  {'Content-Type': 'application/json'})
    with urlopen(req, timeout=300) as response:
        t = json.load(response)['timings']
    print('warmup' if n == 64 else 'proof', t)
PY
```

Compare `predicted_per_second` on the **proof** line. Draft acceptance is `draft_n_accepted / draft_n` when present. Repeat with DSpark disabled. For cache-only comparisons, change `-ctk` and `-ctv` to `q4_0` without changing the GGUF. Forced output length is useful for timing, not for grading answers.
