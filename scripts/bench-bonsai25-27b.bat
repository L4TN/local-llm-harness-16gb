@echo off
REM Benchmark do Ternary-Bonsai-2.5-27B com o llama-server ja rodando (porta 8080).
REM Uso: bench-bonsai25-27b.bat [port] [tokens] [runs]
REM      bench-bonsai25-27b.bat 8080 256 2
setlocal
set PS1=%~dp0bench-bonsai25-27b.ps1
if not exist "%PS1%" (
    echo [ERRO] bench-bonsai25-27b.ps1 nao encontrado em %PS1%
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
exit /b %errorlevel%