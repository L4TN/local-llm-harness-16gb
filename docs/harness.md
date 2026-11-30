# Daily-driver harness: wiring a local 27B into OpenCode

`llama-server` exposes an OpenAI-compatible `/v1` API. That is the whole trick: any harness that can talk to OpenAI-compatible providers can use the model on the AI box as if it were a cloud endpoint. This document records the wiring that made the local model a practical daily driver — autostart, same-LAN access, macOS tunnel and optional remote exposure.

Replace `<AI-BOX-IP>`, `<EXACT_MODEL_ALIAS>` and `<YOUR-NGROK-DOMAIN>` with your own values. They are intentionally placeholders; no machine address or tunnel URL is baked into this repository.

## 1. Server autostart (Windows)

Use *Task Scheduler* → **Create Task** → Triggers: **At log on (any user)** → Action: start a canonical launcher, e.g. `C:\Users\<you>\local-llm-harness-16gb\scripts\start-bonsai25-27b-ptq1-mtp-32k.bat`. Check *Run with highest privileges* and *Start only if the following network connection is available: any connection*.

The launchers bind `0.0.0.0:1234`. Keep the network profile private:

```bat
powershell -Command "Set-NetConnectionProfile -InterfaceAlias 'Wi-Fi' -NetworkCategory Private"
netsh advfirewall firewall add rule name="llama-server-1234" dir=in action=allow protocol=TCP localport=1234
```

For a 24/7 box, disable sleep, hibernation and the auto-reboot-with-user-logged-on Windows Update policy. The MTP launchers also expose `--metrics` for monitoring.

> The endpoint has no authentication by design. Bind `0.0.0.0` only on a trusted LAN; put an authenticated reverse proxy in front of it before exposing it to the internet.

## 2. OpenCode provider

Local, same-LAN configuration (`~/.config/opencode/opencode.json` on macOS/Linux, `%USERPROFILE%\.config\opencode\opencode.json` on Windows):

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
          "capabilities": {
            "tools": true,
            "reasoning": { "supported": true, "effort": ["none", "minimal", "low", "medium", "high", "max"] }
          },
          "compatibility": { "reasoningField": "reasoning_content" },
          "limit": { "context": 45056, "output": 8192 }
        }
      }
    }
  },
  "model": "local-llama/<EXACT_MODEL_ALIAS>",
  "small_model": "local-llama/<EXACT_MODEL_ALIAS>"
}
```

The model alias must match the `--alias` used by the launcher (for example `bonsai25-27b`, `qwen3.8-27b-iq3xxs`). `apiKey` is a placeholder because llama.cpp does not require one locally.

## 3. macOS tunnel (EHOSTUNREACH workaround)

macOS blocks unsigned CLI binaries from connecting to `192.168.x.x`, but allows `127.0.0.1` and `/usr/bin/python3`. A four-line TCP forwarder solves it without touching the harness config:

```python
# ~/.config/opencode/tunnel.py — 127.0.0.1:1234 -> <AI-BOX-IP>:1234
import socket
import socketserver

UPSTREAM = ("<AI-BOX-IP>", 1234)

class Forward(socketserver.BaseRequestHandler):
    def handle(self):
        with socket.create_connection(UPSTREAM) as upstream:
            while True:
                data = self.request.recv(65536)
                if not data:
                    break
                upstream.sendall(data)
                reply = upstream.recv(65536)
                if not reply:
                    break
                self.request.sendall(reply)

class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

if __name__ == "__main__":
    Server(("127.0.0.1", 1234), Forward).serve_forever()
```

Keep it alive with `~/Library/LaunchAgents/com.local.llama-tunnel.plist` (`RunAtLoad` + `KeepAlive`), then point OpenCode at `http://127.0.0.1:1234/v1` as if the server were on the Mac.

## 4. Remote access via ngrok

```bat
ngrok http --region sa 1234
```

Use the generated HTTPS URL with `/v1` appended as `baseURL`, and add the header `ngrok-skip-browser-warning: true`. Because a free ngrok domain changes between sessions, use a reserved domain if the harness config must stay stable. Add authentication before sharing the endpoint with other people.

## 5. Diagnostics

```powershell
curl.exe -i http://127.0.0.1:1234/v1/models     # from the Mac, through the tunnel
netstat -ano | findstr 1234                      # Windows: is the server listening?
nvidia-smi                                      # VRAM in use after a cold start
```

A healthy server logs `listening on http://0.0.0.0:1234`. If VRAM stays near idle after a load, check that the CUDA DLLs (`cudart64_13`, `cublas64_13`, `cublasLt64_13`) sit next to `llama-server.exe` — otherwise the build silently falls back to CPU.
