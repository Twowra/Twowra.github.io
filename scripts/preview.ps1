$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot
try {
    Write-Host "正在启动 Hugo 本地预览（含草稿）：http://localhost:1313/" -ForegroundColor Cyan
    & hugo server -D --disableFastRender
} finally {
    Pop-Location
}