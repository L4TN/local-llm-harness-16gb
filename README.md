# Local LLM Harness — 16 GB, One GPU, No Cloud

<p align="center">
  <img src="https://img.shields.io/badge/Windows%2011-0078D6?style=flat&logo=windows&logoColor=white" />
  <img src="https://img.shields.io/badge/CUDA%2013.3-76B900?style=flat&logo=nvidia&logoColor=white" />
  <img src="https://img.shields.io/badge/llama.cpp-GGUF-b10586" />
  <img src="https://img.shields.io/badge/Speculative%20decoding-MTP%20%2B%20DSpark-0A66C2" />
  <img src="https://img.shields.io/badge/VRAM-16311_MiB-8A2BE2" />
</p>

A 27B model on a single consumer GPU, wired into an agentic harness you can actually use every day.

This repo is the engineering log behind that setup: **validated llama.cpp configurations**, **MTP / DSpark speculative decoding**, **measured VRAM and throughput for every context window**, and an **OpenAI-compatible endpoint** consumed by [OpenCode](https://opencode.ai) as a local daily driver. No cloud bill, no rented GPU, no guesswork — the useful window is the one that still holds 50+ tok/s after the KV cache is accounted for.

> The ambition was simple: make a local model good enough to carry day-to-day agent work — the kind of capability that, months earlier, meant calling a closed frontier API. The numbers below are measurements on real hardware, not a claim of parity. Judge them yourself; every launcher reproduces the exact flags used.

## What is here

| | |
|---|---|
| **Hardware** | ASUS RTX 5060 Ti 16 GB — 16311 MiB total, ~15.9 GB usable (97–98%) |
| **Models** | Qwen3.8-27B (UD-IQ4_XS, UD-IQ3_XXS, ByteShape IQ3_XXS 2.88bpw), Inkling-2-Mini, Ternary-Bonsai-2.5-27B |
| **Techniques** | Native MTP (`draft-mtp`, n=3), DSpark drafter, `flash-attn on`, q8_0 / q4_0 KV caches, `parallel 1`, `--fit off` |
| **Evidence** | Systematic grid at 32K/64K/100K/128K/148K + measured limit + measured collapse → [`tools/bench-results-v2.csv`](tools/bench-results-v2.csv) |
| **Integration** | OpenAI-compatible `/v1` API, OpenCode provider config, local TCP tunnel, optional ngrok exposure |

## Validated profiles

One launcher per profile. Each `.ps1` has a double-clickable `.bat` twin except where noted.

| Launcher | Quant / KV | Context | VRAM | Prompt → Gen | Draft accept |
|---|---|---|---|---|---|
| [`start-iq4-45k-q8.ps1`](scripts/start-iq4-45k-q8.ps1) | IQ4_XS · q8_0 | 45,056 | 15860 MiB (97.2%) | 94.85 → 45.55 t/s | 76.2% |
| [`start-iq4-90k-q4.ps1`](scripts/start-iq4-90k-q4.ps1) | IQ4_XS · q4_0 | 90,000 | 15854 MiB (97.2%) | 107.26 → 46.28 t/s | 72.3% |
| [`start-iq3-160k-q4.ps1`](scripts/start-iq3-160k-q4.ps1) | IQ3_XXS · q4_0 | 160,000 | 15528 MiB (95.2%) | 85.99 → 57.05 t/s | 76.2% |
| [`start-iq3-100k-q8.ps1`](scripts/start-iq3-100k-q8.ps1) | IQ3_XXS · q8_0 | 100,000 | 15452 MiB (94.7%) | 84.24 → 57.44 t/s | 80.0% |
| [`start-iq3xxs-2.88bpw-184k-q4.ps1`](scripts/start-iq3xxs-2.88bpw-184k-q4.ps1) | ByteShape 9.24 GiB · q4_0 | 188,416 | 15359–15391 MiB (94.2%) | 945–1055 → 51–53 t/s | 60–64% |
| [`start-iq3xxs-2.88bpw-120k-q8.ps1`](scripts/start-iq3xxs-2.88bpw-120k-q8.ps1) | ByteShape 9.24 GiB · q8_0 | 122,880 | 15474 MiB (94.9%) | ~962 → 51.2 t/s | 58.8% |
| [`start-inkling2-mini-ud-iq3xxs-100k-q8.bat`](scripts/start-inkling2-mini-ud-iq3xxs-100k-q8.bat) | Inkling-2-Mini + DSpark n=2 · f16/q8_0 | 102,400 | 15721 MiB (96.4%) | 256.9 → 63.6 t/s | 52.3% |
| [`start-bonsai25-27b-pq2-mtp-32k.bat`](scripts/start-bonsai25-27b-pq2-mtp-32k.bat) | Bonsai-2.5 PQ2_0 · q8_0 | 32,768 | 9638 MiB (59.1%) | 965 → 84.8 t/s | 65% |
| [`start-bonsai25-27b-ptq1-mtp-32k.bat`](scripts/start-bonsai25-27b-ptq1-mtp-32k.bat) | Bonsai-2.5 PTQ1_0 · q8_0 | 32,768 | see script | `fast` / `thinking` profiles | n=3 |

Rules learned the hard way, and encoded in those launchers:

- `parallel 1` + `--fit off` are required to reach the limit — otherwise llama.cpp shares or auto-reduces the KV cache.
- MTP is **native to the GGUF** (`nextn_predict_layers=1`); no separate draft model for the Qwen runs.
- The KV cache, not checkpoints, is the VRAM bottleneck: `--ctx-checkpoints 0` did nothing at 128K.
- More drafter steps are not automatically better: at 100K, DSpark `n=2` beat `n=3` by 8.5% by cutting batch-verification cost.
- The drafter can lose to no drafter once the context fills (~59K prompt: 26.6 t/s with DSpark vs 34.0 t/s without).

### Where the wall is

| Profile | Limit | First collapse |
|---|---|---|
| IQ4_XS · q8_0 | 45K | 50K → 10.75 t/s gen |
| IQ4_XS · q4_0 | 90K | 100K → 8.25 t/s gen |
| IQ3_XXS · q4_0 | 160K | 170K → 5.76 t/s prompt |
| IQ3_XXS · q8_0 | 100K | 110K → 5.72 t/s prompt |
| ByteShape · q4_0 | 184K | 192K → ~15600 MiB, little headroom |
| Inkling-2-Mini + DSpark | 100K | 120K → 24.9 t/s, ~2.4× slower than no drafter |

Full raw grid — including the collapse cases and the KV ladders — lives in [`tools/bench-results-v2.csv`](tools/bench-results-v2.csv). The former per-context `start-*` variants were consolidated: the same context is reproducible with the `-Ctx` / `[ctx]` argument of the canonical launchers.

## Quick start

```powershell
nvidia-smi                       # expect 16311 MiB, driver 610.88, CUDA UMD 13.3
mkdir C:\llamacpp
# extract llama-b10586-bin-win-cuda-13.3-x64.zip AND cudart-llama-bin-win-cuda-13.3-x64.zip into C:\llamacpp
C:\llamacpp\llama-server.exe --version   # must show GGML_CUDA=1, not Vulkan
mkdir C:\modelos
.\run.ps1                        # interactive picker: precision (45K) or context (160K)
```

Open <http://127.0.0.1:1234> for the WebUI, or point any OpenAI-compatible client at `http://<AI-BOX-IP>:1234/v1`.

Detailed setup, model download links, methodology and the KV ladders: [`docs/tutorial.md`](docs/tutorial.md).
Haystack notes for Inkling-2-Mini + DSpark: [`docs/inkling-2-mini.md`](docs/inkling-2-mini.md).
Daily-driver harness (OpenCode config, tunnel, autostart, remote access): [`docs/harness.md`](docs/harness.md).

## Daily-driver harness

`llama-server` speaks the OpenAI `/v1` protocol, so the harness does not care that the model is local:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "provider": {
    "local-llama": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "Local llama.cpp",
      "options": {
        "baseURL": "http://<AI-BOX-IP>:1234/v1",
        "apiKey": "sk-local"
      },
      "models": {
        "<EXACT_MODEL_ALIAS>": {
          "name": "Qwen3.8-27B @ 16 GB",
          "limit": { "context": 45056, "output": 8192 }
        }
      }
    }
  },
  "model": "local-llama/<EXACT_MODEL_ALIAS>"
}
```

On macOS, unsigned CLI binaries can hit `EHOSTUNREACH` on private LAN addresses; a small Python forwarder from `127.0.0.1:1234` to the AI box, kept alive by a LaunchAgent, sidesteps it. For access away from home, `ngrok http 1234` exposes the same endpoint. All addresses are placeholders here — see [`docs/harness.md`](docs/harness.md) for the full setup.

## Environment

| Component | Value |
|---|---|
| GPU | ASUS RTX 5060 Ti PCIe 5.0 — 16311 MiB |
| Motherboard | ASUS PRIME B350M (PCIe 3.0 x16, ~15.75 GB/s) |
| Driver / CUDA | 610.88 / 13.3 UMD |
| OS | Windows 11 22H2, PowerShell 5.1 |
| llama.cpp | b10586 (`GGML_CUDA=1`), CUDA 13.3 build |
| Additional builds | PrismML b12232+ (PQ2_0), b12633 (ByteShape 2.88bpw), Unsloth b12651 (DSpark) |
| Measurement | `chat/completions`, 36 tok prompt / 70 tok gen, MTP n=3, flash-attn on, `clear-vram` between cases |
| Validated | 2026-08-22, systematically revalidated; newer model families revalidated 2026-11 |

> The card runs at PCIe 3.0 x16 even though it is a 5.0 part. Numbers reflect that bandwidth ceiling; PCIe 4.0/5.0 systems will differ.

## References

- [unsloth/Qwen3.8-27B-GGUF](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF)
- [byteshape/Qwen3.8-27B-GGUF](https://huggingface.co/byteshape/Qwen3.8-27B-GGUF)
- [unsloth/Inkling-2-Mini-GGUF](https://huggingface.co/unsloth/Inkling-2-Mini-GGUF)
- [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)
- [Community discussion #26](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/discussions/26)
