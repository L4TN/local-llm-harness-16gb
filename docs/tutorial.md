# Tutorial — 27B-class inference on a single 16 GB GPU

Measured on real hardware. Every configuration in this repository reproduces the exact flags used in the measurements.

## Environment

| Component | Version |
|---|---|
| GPU | ASUS RTX 5060 Ti PCIe 5.0 — 16311 MiB |
| Driver / CUDA | 610.88 / 13.3 (UMD) |
| OS | Windows 11 22H2, PowerShell 5.1 |
| llama.cpp | b10586 (`GGML_CUDA=1`), CUDA 13.3 |
| Method | MTP n=3, `flash-attn on`, `parallel 1`, `threads 6`, `batch/ubatch 512`, `chat/completions` 36 tok prompt / 70 tok gen, `clear-vram` between cases |

The card runs at PCIe 3.0 x16 (~15.75 GB/s) on a B350M board. Treat the numbers as a worst-case bandwidth baseline.

## Models

| Quant | File | Size | Source |
|---|---|---|---|
| UD-IQ4_XS | `Qwen3.8-27B-UD-IQ4_XS.gguf` | 14.25 GB | [Hugging Face](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/resolve/main/Qwen3.8-27B-UD-IQ4_XS.gguf) |
| UD-IQ3_XXS | `Qwen3.8-27B-UD-IQ3_XXS.gguf` | 10.9 GB | [Hugging Face](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/resolve/main/Qwen3.8-27B-UD-IQ3_XXS.gguf) |
| IQ3_XXS 2.88bpw | `Qwen3.8-27B-IQ3_XXS-2.88bpw.gguf` | 9.24 GiB | [Hugging Face](https://huggingface.co/byteshape/Qwen3.8-27B-GGUF/resolve/main/Qwen3.8-27B-IQ3_XXS-2.88bpw.gguf) |
| Inkling-2-Mini UD-IQ3_XXS + DSpark | see [model notes](inkling-2-mini.md) | 10.86 GiB + 480 MiB drafter | [Hugging Face](https://huggingface.co/unsloth/Inkling-2-Mini-GGUF) |

Models live outside the repo, e.g. `C:\modelos`.

## Methodology

Systematic grid at `32K / 64K / 100K / 128K / 148K`, then the measured limit and the first collapse (+5K/+10K). For each case:

1. `clear-vram` (kill `llama-server`, confirm with `nvidia-smi`).
2. Load with `--fit off --load-mode none --no-warmup`, poll `/health` up to 200 s.
3. Capture `nvidia-smi memory.used` and the KV buffer size from the server log (main + draft).
4. `POST /v1/chat/completions` with `max_tokens=70`, `temperature=1`, `top_p=0.95`.
5. Record `timings.prompt_per_second`, `predicted_per_second`, `draft_n` and `draft_n_accepted`.

Collapse criterion: `prompt < 15 t/s` or `generation < 15 t/s` (quadratic attention). Raw results, including failed cases, are in [`tools/bench-results-v2.csv`](../tools/bench-results-v2.csv).

## Results

Total VRAM 16311 MiB. Stable ceiling ~15.9 GB (97–98%).

### Qwen3.8-27B · UD-IQ4_XS (14.25 GB)

| KV | Safe | Limit | Collapse |
|---|---|---|---|
| q8_0 | 32K — 15705 MiB, 92.73 / 52.68 t/s | **45K — 15860 MiB, 94.85 / 45.55 t/s, 76.2% draft** | 50K — 27.86 / 10.75 t/s |
| q4_0 | 32K — 15105 MiB, 110.37 / 46.18 t/s; 64K, 80K | **90K — 15854 MiB, 107.26 / 46.28 t/s, 72.3% draft** | 100K — 23.07 / 8.25 t/s |

Reproduce with [`start-iq4-45k-q8.ps1`](../scripts/start-iq4-45k-q8.ps1) or [`start-iq4-90k-q4.ps1`](../scripts/start-iq4-90k-q4.ps1).

### Qwen3.8-27B · UD-IQ3_XXS (10.9 GB)

| KV | Safe | Limit | Collapse |
|---|---|---|---|
| q4_0 | 32K / 64K / 100K / 128K / 148K / 150K | **160K — 15528 MiB, 85.99 / 57.05 t/s, 76.2% draft** | 170K — prompt 5.76 t/s (generation still 57.14) |
| q8_0 | 32K — 12590 MiB, 82.80 / 46.67 t/s; 64K — 13902 MiB, 87.33 / 57.16 t/s | **100K — 15452 MiB, 84.24 / 57.44 t/s, 80.0% draft** | 110K / 120K — prompt ~5.7 t/s |

Reproduce with [`start-iq3-160k-q4.ps1`](../scripts/start-iq3-160k-q4.ps1) or [`start-iq3-100k-q8.ps1`](../scripts/start-iq3-100k-q8.ps1).

### ByteShape IQ3_XXS 2.88bpw (9.24 GiB, b12633 / CUDA 13.5)

Requires `--load-mode mmap` (the system has 15.8 GB RAM) and `--no-mmproj`. MTP n=3, flash-attn on, batch/ubatch 512.

| KV | Recommended | Headroom notes |
|---|---|---|
| q4_0 | **184K (188416) — 15359–15391 MiB, 945–1055 / 51–53 t/s, 60–64% draft** | 192K uses ~15600 MiB; 176K leaves more slack |
| q8_0 | **120K (122880) — 15474 MiB, ~962 / 51.2 t/s, 58.8% draft** | 124K = 15657 MiB; 128K = 15769 MiB, prompt drops to 712–780 t/s |

Generation is effectively identical (~51 t/s); Q8 buys KV precision at the cost of ~64K context. `--ctx-checkpoints 0` does not reduce VRAM — the KV cache is the bottleneck. Reproduce with the two `start-iq3xxs-2.88bpw-*` launchers; both accept `-Ctx` for the other rows above.

### Inkling-2-Mini + DSpark (Unsloth b12651)

The KV ladder at 122880 decided the config: `f16/f16` = 344 MiB free (rejected), `f16/q8_0` = 421 MiB (approved). Final: **100K (102400)**, KV f16/q8_0, ubatch 128, DSpark n=2 → **15721 MiB used / 590 MiB free, 256.9 / 63.6 t/s, 52.3% draft acceptance**. Without the drafter: 61.3 t/s with 1683 MiB free. At 120K the drafter collapses to 24.9 t/s. With ~59K prompt filled, DSpark loses (26.6 t/s vs 34.0 without).

See [`inkling-2-mini.md`](inkling-2-mini.md) for versions, hashes, the DSpark fix and the full context curve.

### Ternary-Bonsai-2.5-27B (PrismML fork)

PQ2_0 (type 142) only loads in `prism-ml/llama.cpp`; the stock build rejects it. **PQ2_0**: 32768 ctx, KV q8_0/q8_0, ubatch 512 → **9638 MiB used / 6415 MiB free**, prefill 965 t/s with ~4K prompt, 84.8 t/s generation (65% MTP acceptance); 68.9 t/s on short prompts. Rejected: KV f16/f16, `n-max` 4/5. PTQ1_0 uses the same MTP path with `fast` / `thinking` profiles. The `.bat` launchers accept `[profile] [ctx] [ubatch]` and a `bench` mode.

## Install

```powershell
nvidia-smi                                  # 610.88 / CUDA 13.3 / 16311 MiB
mkdir C:\llamacpp
# extract llama-b10586-bin-win-cuda-13.3-x64.zip and cudart-llama-bin-win-cuda-13.3-x64.zip into C:\llamacpp
C:\llamacpp\llama-server.exe --version       # GGML_CUDA=1, not Vulkan
mkdir C:\modelos
# download the GGUFs listed above into C:\modelos
.\run.ps1                                   # or a canonical launcher from scripts/
```

WebUI: <http://127.0.0.1:1234>. Point a harness at `http://127.0.0.1:1234/v1` — see [`docs/harness.md`](harness.md).

Manual command for a different context / KV:

```powershell
$env:LLAMA_ARG_CHAT_TEMPLATE_KWARGS = '{"preserve-thinking":true,"reasoning_effort":"medium"}'
C:\llamacpp\llama-server.exe -m C:\modelos\Qwen3.8-27B-UD-IQ4_XS.gguf --device CUDA0 --spec-draft-device CUDA0 --gpu-layers-draft all --spec-type draft-mtp --spec-draft-n-max 3 --n-gpu-layers all --threads 6 --fit off --load-mode none --no-warmup --flash-attn on --ctx-size 45056 --parallel 1 --cache-type-k q8_0 --cache-type-v q8_0 --batch-size 512 --ubatch-size 512 --jinja --temp 1 --top-p 0.95 --top-k 20 --reasoning auto --reasoning-preserve --reasoning-effort medium --host 127.0.0.1 --port 1234
```

`reasoning_effort xhigh` needs `max_tokens >= 6000` or responses appear empty.

## References

- [unsloth/Qwen3.8-27B-GGUF](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF)
- [byteshape/Qwen3.8-27B-GGUF](https://huggingface.co/byteshape/Qwen3.8-27B-GGUF)
- [unsloth/Inkling-2-Mini-GGUF](https://huggingface.co/unsloth/Inkling-2-Mini-GGUF)
- [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)
- [Discussion #26](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/discussions/26)
