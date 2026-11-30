# Launchers

One launcher per validated profile. Each `.ps1` has a double-clickable `.bat` twin. Models stay outside the repo (`C:\modelos`, unless the launcher says otherwise) and the server binary lives at `C:\llamacpp\llama-server.exe`.

| Launcher | Purpose | Flags that matter | Measured |
|---|---|---|---|
| [`start-iq4-45k-q8.ps1`](start-iq4-45k-q8.ps1) | IQ4_XS, high precision, KV q8_0 | ctx 45056, MTP n=3, `--fit off`, `--load-mode none` | 15860 MiB, 94.85 / 45.55 t/s, draft 76.2% |
| [`start-iq4-90k-q4.ps1`](start-iq4-90k-q4.ps1) | IQ4_XS, precision + long context | ctx 90000, KV q4_0 | 15854 MiB, 107.26 / 46.28 t/s, draft 72.3% |
| [`start-iq3-160k-q4.ps1`](start-iq3-160k-q4.ps1) | IQ3_XXS, maximum context | ctx 160000, KV q4_0 | 15528 MiB, 85.99 / 57.05 t/s, draft 76.2% |
| [`start-iq3-100k-q8.ps1`](start-iq3-100k-q8.ps1) | IQ3_XXS, KV precision | ctx 100000, KV q8_0 | 15452 MiB, 84.24 / 57.44 t/s, draft 80.0% |
| [`start-iq3xxs-2.88bpw-184k-q4.ps1`](start-iq3xxs-2.88bpw-184k-q4.ps1) | ByteShape 9.24 GiB, maximum context | ctx 188416, `--load-mode mmap`, `--no-mmproj`, accepts `-Ctx` | 15359–15391 MiB, 51–53 t/s, draft 60–64% |
| [`start-iq3xxs-2.88bpw-120k-q8.ps1`](start-iq3xxs-2.88bpw-120k-q8.ps1) | ByteShape 9.24 GiB, better KV | ctx 122880, q8_0, accepts `-Ctx` | 15474 MiB, ~51.2 t/s, draft 58.8% |
| [`start-inkling2-mini-ud-iq3xxs-100k-q8.bat`](start-inkling2-mini-ud-iq3xxs-100k-q8.bat) | Inkling-2-Mini + DSpark n=2 | `[ctx] [ctk] [ctv] [ubatch] [nmax]`, auto-downloads GGUFs | 15721 MiB, 63.6 t/s, draft 52.3% |
| [`start-bonsai25-27b-pq2-mtp-32k.bat`](start-bonsai25-27b-pq2-mtp-32k.bat) | Bonsai-2.5 PQ2_0, speed | `[fast\|thinking] [ctx] [ubatch]`, `bench` mode, PrismML fork | 9638 MiB, 84.8 t/s, draft 65% |
| [`start-bonsai25-27b-ptq1-mtp-32k.bat`](start-bonsai25-27b-ptq1-mtp-32k.bat) | Bonsai-2.5 PTQ1_0, daily driver | `[fast\|thinking] [ctx] [ubatch]`, `bench` mode, PrismML fork | 32768 ctx, q8_0 KV, MTP n=3 |
| [`clear-vram.ps1`](clear-vram.ps1) | Kill `llama-server.exe` and free VRAM | — | ~400 MiB idle after run |
| [`bench-bonsai25-27b.ps1`](bench-bonsai25-27b.ps1) | Probe a live Bonsai server for t/s and draft acceptance | port 1234 | prints `predicted_per_second`, `draft_n`, `draft_n_accepted` |

## Typical flow

```powershell
.\scripts\start-iq4-45k-q8.ps1        # precision, 45K
.\scripts\clear-vram.ps1              # switch profiles
.\scripts\start-iq3-160k-q4.ps1       # context, 160K
.\scripts\clear-vram.ps1
nvidia-smi                            # ~400 MiB used
```

## Where did the other `start-*` scripts go?

The earlier grid had one file per context (`32k`, `64k`, `100k`, `128k`, `148k`, plus collapse cases such as `50k`, `110k`, `170k`). Those were generator output, not separate configurations: every one of them differs only in `--ctx-size` and `--cache-type-k/v`. They were consolidated into the launchers above, which expose the same knobs:

- Qwen launchers: edit `-Ctx` / `$CTX`, or use `-Ctx` on the ByteShape scripts.
- Inkling launcher: `[ctx] [ctk] [ctv] [ubatch] [nmax]`.
- Bonsai launchers: `[fast|thinking] [ctx] [ubatch]`.

The measurements — including every collapse case — remain in [`tools/bench-results-v2.csv`](../tools/bench-results-v2.csv), so no evidence was lost. Running `tools/bench-grid-v2.ps1` rebuilds the grid on demand.
