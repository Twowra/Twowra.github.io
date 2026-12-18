[CmdletBinding()]
param(
    [string]$Message = '',
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot

function Resolve-GitExe {
    $cmd = Get-Command git -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $fallback = "C:\Users\TWOWR\Desktop\bloger\Git\cmd\git.exe"
    if (Test-Path $fallback) { return $fallback }
    throw "未找到 git.exe，请先安装 Git 或将其加入 PATH。"
}

$gitExe = Resolve-GitExe
Write-Host "使用 Git：$gitExe" -ForegroundColor Cyan

Push-Location $repoRoot
try {
    Write-Host "1/3 运行 Hugo 构建校验..." -ForegroundColor Cyan
    & hugo --gc --minify
    if ($LASTEXITCODE -ne 0) {
        throw "Hugo 构建失败（退出码 $LASTEXITCODE），已中止发布。"
    }

    Write-Host "2/3 检查仓库变更状态..." -ForegroundColor Cyan
    $status = & $gitExe status -s
    if (-not $status) {
        Write-Host "工作区没有需要提交的更改。" -ForegroundColor Yellow
        return
    }
    $status | ForEach-Object { Write-Host "  $_" }

    if ($DryRun) {
        Write-Host "[DryRun] 校验完成，未执行 git commit / push。" -ForegroundColor Green
        return
    }

    if ([string]::IsNullOrWhiteSpace($Message)) {
        $Message = Read-Host "请输入本次提交说明（留空默认 'update blog'）"
        if ([string]::IsNullOrWhiteSpace($Message)) {
            $Message = "update blog"
        }
    }

    Write-Host "3/3 提交并推送至 origin main..." -ForegroundColor Cyan
    & $gitExe add -A
    & $gitExe commit -m $Message
    if ($LASTEXITCODE -ne 0) {
        throw "git commit 失败。"
    }
    & $gitExe push origin main
    if ($LASTEXITCODE -ne 0) {
        throw "git push 失败。"
    }
    Write-Host "推送成功！GitHub Actions 将在约 1 分钟内完成部署。" -ForegroundColor Green
} finally {
    Pop-Location
}