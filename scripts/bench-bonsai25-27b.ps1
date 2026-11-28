param(
    [int]$Port = 8080,
    [int]$Tokens = 256,
    [string]$Prompt = 'Explique em um paragrafo o que e atencao hibrida em um modelo de linguagem e por que ela reduz o custo do KV cache.',
    [int]$Runs = 2
)
$ErrorActionPreference = 'Stop'
$base = "http://127.0.0.1:$Port"

try {
    $h = Invoke-RestMethod "$base/health" -TimeoutSec 5
    if ($h.status -ne 'ok') { throw "health=$($h.status)" }
} catch {
    Write-Host "[ERRO] Servidor nao respondeu em $base/health. Suba o start-bonsai25-27b-pq2-mtp-32k.bat primeiro." -ForegroundColor Red
    exit 1
}

$props = Invoke-RestMethod "$base/props" -TimeoutSec 10
$alias = $props.model_alias
$nctx = $props.default_generation_settings.n_ctx

Write-Host ""
Write-Host "=== Benchmark Ternary-Bonsai-2.5-27B (MTP) ===" -ForegroundColor Cyan
Write-Host ("  endpoint : {0}/v1/chat/completions" -f $base)
Write-Host ("  modelo   : {0}" -f $alias)
Write-Host ("  n_ctx    : {0}" -f $nctx)
Write-Host ("  tokens   : {0}  (runs: {1})" -f $Tokens, $Runs)
Write-Host ""

$body = @{
    model      = $alias
    messages   = @(@{ role = 'user'; content = $Prompt })
    max_tokens = $Tokens
    stream     = $false
} | ConvertTo-Json -Depth 6 -Compress

$best = $null
for ($i = 1; $i -le $Runs; $i++) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = Invoke-RestMethod "$base/v1/chat/completions" -Method Post -ContentType 'application/json' -Body $body -TimeoutSec 1800
    $sw.Stop()
    $t = $r.timings
    $accept = if ($t.draft_n -gt 0) { 100.0 * $t.draft_n_accepted / $t.draft_n } else { 0 }
    Write-Host ("[run {0}] prompt {1,6} tok @ {2,7:N1} t/s | gen {3,5} tok @ {4,7:N1} t/s | draft_n={5} accepted={6} ({7:N1}%) | wall {8:N1}s | finish={9}" -f `
        $i, $t.prompt_n, $t.prompt_per_second, $t.predicted_n, $t.predicted_per_second, `
        $t.draft_n, $t.draft_n_accepted, $accept, $sw.Elapsed.TotalSeconds, $r.choices[0].finish_reason)
    if (-not $best -or $t.predicted_per_second -gt $best.predicted_per_second) { $best = $t }
}

$msg = $r.choices[0].message
$reason = if ($msg.PSObject.Properties.Name -contains 'reasoning_content') { [string]$msg.reasoning_content } else { '' }
Write-Host ""
Write-Host ("MELHOR: {0:N1} tokens/s de geracao (predicted_per_second) | {1:N1} t/s de prompt" -f $best.predicted_per_second, $best.prompt_per_second) -ForegroundColor Green
if ($best.draft_n -gt 0) {
    Write-Host ("MTP    : {0} tokens draftados, {1} aceitos ({2:N1}% de aceitacao)" -f `
        $best.draft_n, $best.draft_n_accepted, (100.0 * $best.draft_n_accepted / $best.draft_n)) -ForegroundColor Green
} else {
    Write-Host "MTP    : nao engajado (draft_n=0) - confira --spec-type draft-mtp e o arquivo -mtp.gguf" -ForegroundColor Yellow
}
Write-Host ("Saida  : {0} chars de content + {1} chars de reasoning" -f ([string]$msg.content).Length, $reason.Length)

Write-Host ""
Write-Host "=== /metrics (amostra) ===" -ForegroundColor Cyan
try {
    $m = (Invoke-WebRequest "$base/metrics" -TimeoutSec 10).Content
    ($m -split "`n") | Where-Object { $_ -match '^(llama_tokens_predicted_total|llama_tokens_predicted_seconds_total|llama_prompt_tokens_total|llama_requests_total|llama_draft|llama_spec)' } | ForEach-Object { "  " + $_.Trim() }
} catch {
    Write-Host "  [aviso] /metrics indisponivel: $($_.Exception.Message)" -ForegroundColor Yellow
}
Write-Host ""
