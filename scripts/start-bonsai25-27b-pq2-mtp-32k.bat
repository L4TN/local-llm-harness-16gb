@echo off
REM ============================================================================
REM  Ternary-Bonsai-2.5-27B  PQ2_0 (MTP embutido)  -  fork PrismML
REM  GGUF: prism-ml/Ternary-Bonsai-2.5-27B-GGUF  -  arch qwen35 hibrido 65 camadas
REM  Exige fork prism-ml/llama.cpp (b12232+). Build stock rejeita PQ2_0 (type 142).
REM  Alvo: RTX 5060 Ti 16 GB  -  ctx 32768  -  KV q8_0/q8_0  -  ubatch 512
REM  MTP: --spec-type draft-mtp  n-max 3  n-min 0  p-min 0
REM  Medido: 9638 MiB usados / 6415 MiB livres; ~4k de prompt 965 t/s de prefill,
REM          geracao 84.8 t/s (aceitacao MTP 65%) e 68.9 t/s em prompt curto
REM  Uso: start-bonsai25-27b-pq2-mtp-32k.bat [fast ou thinking] [ctx] [ubatch]
REM       start-bonsai25-27b-pq2-mtp-32k.bat bench   (bench do servidor ativo)
REM ============================================================================
setlocal

set LLAMA=C:\llamacpp-prism\bin\llama-server.exe
set MODEL=C:\Users\Administrator\Documents\AI\Ternary-Bonsai-2.5-27B-PQ2_0-mtp.gguf
set MODEL_URL=https://huggingface.co/prism-ml/Ternary-Bonsai-2.5-27B-GGUF/resolve/main/Ternary-Bonsai-2.5-27B-PQ2_0-mtp.gguf
set BENCH=%~dp0bench-bonsai25-27b.ps1
set PORT=8080

set PROFILE=fast
set CTX=32768
set UBATCH=512
if not "%~1"=="" set PROFILE=%~1
if not "%~2"=="" set CTX=%~2
if not "%~3"=="" set UBATCH=%~3

if /i "%PROFILE%"=="bench" (
    if not exist "%BENCH%" (
        echo [ERRO] bench-bonsai25-27b.ps1 nao encontrado em %BENCH%
        exit /b 1
    )
    powershell -NoProfile -ExecutionPolicy Bypass -File "%BENCH%"
    exit /b %errorlevel%
)

if /i "%PROFILE%"=="thinking" (
    set GEN_TEMP=1.0
    set GEN_TOPP=0.95
    set GEN_TOPK=20
    set GEN_MINP=0
    set GEN_PRESENCE=0.0
    set REASONING=on
    set EFFORT=xhigh
) else (
    set PROFILE=fast
    set GEN_TEMP=0.7
    set GEN_TOPP=0.80
    set GEN_TOPK=20
    set GEN_MINP=0
    set GEN_PRESENCE=1.5
    set REASONING=off
    set EFFORT=medium
)

if not exist "%LLAMA%" (
    echo [ERRO] llama-server.exe nao encontrado em %LLAMA%
    echo [ERRO] Baixe o fork PrismML ^(release prism-b12232-f702476^):
    echo [ERRO] llama-prism-b12232-f702476-bin-win-cuda-13.3-x64.zip
    exit /b 1
)

if not exist "C:\llamacpp-prism\bin\cudart64_13.dll" (
    echo [ERRO] Faltam as DLLs CUDA ao lado do llama-server.exe
    echo [ERRO] Baixe cudart-llama-bin-win-cuda-13.3-x64.zip do mesmo release
    echo [ERRO] e extraia cudart64_13.dll, cublas64_13.dll e cublasLt64_13.dll
    echo [ERRO] em C:\llamacpp-prism\bin
    exit /b 1
)

if not exist "%MODEL%" (
    echo [INFO] Modelo nao encontrado em %MODEL%
    echo [INFO] Baixando Ternary-Bonsai-2.5-27B-PQ2_0-mtp.gguf ^(7.0 GiB^)...
    if not exist "C:\Users\Administrator\Documents\AI" mkdir "C:\Users\Administrator\Documents\AI"
    curl.exe -L -C - --retry 10 --retry-delay 5 --fail --progress-bar "%MODEL_URL%" -o "%MODEL%.part"
    if errorlevel 1 (
        echo [ERRO] Falha ao baixar o modelo.
        exit /b 1
    )
    move /y "%MODEL%.part" "%MODEL%" >nul
)

nvidia-smi --query-gpu=name,memory.total,memory.used --format=csv,noheader

echo.
echo Ternary-Bonsai-2.5-27B PQ2_0 MTP ^| perfil %PROFILE% ^| ctx %CTX% ^| KV q8_0/q8_0 ^| ubatch %UBATCH%
echo API/WebUI: http://127.0.0.1:%PORT%
echo Bench:     start-bonsai25-27b-pq2-mtp-32k.bat bench
echo.

"%LLAMA%" ^
  -m "%MODEL%" ^
  --alias bonsai25-27b ^
  --device CUDA0 ^
  --n-gpu-layers 99 ^
  --ctx-size %CTX% ^
  --parallel 1 ^
  --cache-type-k q8_0 ^
  --cache-type-v q8_0 ^
  --batch-size 2048 ^
  --ubatch-size %UBATCH% ^
  --fit off ^
  --load-mode mmap ^
  --no-mmproj ^
  --no-warmup ^
  --flash-attn on ^
  --jinja ^
  --metrics ^
  --temp %GEN_TEMP% ^
  --top-p %GEN_TOPP% ^
  --top-k %GEN_TOPK% ^
  --min-p %GEN_MINP% ^
  --presence-penalty %GEN_PRESENCE% ^
  --reasoning %REASONING% ^
  --reasoning-effort %EFFORT% ^
  --spec-type draft-mtp ^
  --spec-draft-n-max 3 ^
  --spec-draft-n-min 0 ^
  --spec-draft-p-min 0 ^
  --host 127.0.0.1 ^
  --port %PORT%