[CmdletBinding()]
param(
    [string]$Message = '',
    [switch]$DryRun,
    [switch]$SkipSecurityCheck
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$OutputEncoding = [System.Text.Encoding]::UTF8

$repoRoot = Split-Path -Parent $PSScriptRoot

function Resolve-GitExe {
    $cmd = Get-Command git -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $fallback = Join-Path $env:USERPROFILE 'Desktop\bloger\Git\cmd\git.exe'
    if (Test-Path $fallback) { return $fallback }
    throw "未找到 git.exe，请先安装 Git 或将其加入 PATH。"
}

function Invoke-GitSafe {
    param(
        [string]$GitExe,
        [string[]]$GitArgs
    )
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $lines = & $GitExe @GitArgs 2>&1 | ForEach-Object { "$_" }
        return [PSCustomObject]@{
            ExitCode = $LASTEXITCODE
            Output   = @($lines)
        }
    } finally {
        $ErrorActionPreference = $prevEap
    }
}

$gitExe = Resolve-GitExe
Write-Output "使用 Git：$gitExe"

Push-Location $repoRoot
try {
    if (-not $SkipSecurityCheck) {
        Write-Output "1/4 运行发布前安全与隐私体检..."
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & (Join-Path $PSScriptRoot 'security-check.ps1')
        $secCode = $LASTEXITCODE
        $ErrorActionPreference = $prevEap
        if ($secCode -ne 0) {
            throw "安全体检未通过，已中止发布！请先处理上述提示后再推送。"
        }
    }

    Write-Output "2/4 运行 Hugo 构建校验..."
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & hugo --gc --minify 2>&1 | ForEach-Object { "$_" }
    $hugoCode = $LASTEXITCODE
    $ErrorActionPreference = $prevEap
    if ($hugoCode -ne 0) {
        throw "Hugo 构建失败（退出码 $hugoCode），已中止发布。"
    }

    Write-Output "3/4 检查仓库变更状态..."
    $stRes = Invoke-GitSafe -GitExe $gitExe -GitArgs @('-c', 'core.quotepath=false', 'status', '-s')
    if ($stRes.ExitCode -ne 0) {
        $stRes.Output | ForEach-Object { Write-Output $_ }
        throw "git status 失败（退出码 $($stRes.ExitCode)）。"
    }
    $nonEmpty = @($stRes.Output | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($nonEmpty.Count -eq 0) {
        Write-Output "工作区没有需要提交的更改。"
        return
    }
    $nonEmpty | ForEach-Object { Write-Output "  $_" }

    if ($DryRun) {
        Write-Output "[DryRun] 安全体检与构建校验全部通过，未执行 git commit / push。"
        return
    }

    if ([string]::IsNullOrWhiteSpace($Message)) {
        $Message = Read-Host "请输入本次提交说明（留空默认 'update blog'）"
        if ([string]::IsNullOrWhiteSpace($Message)) {
            $Message = "update blog"
        }
    }

    Write-Output "4/4 提交并推送至 origin main..."
    $addRes = Invoke-GitSafe -GitExe $gitExe -GitArgs @('add', '-A')
    $addRes.Output | ForEach-Object { if ($_) { Write-Output $_ } }
    if ($addRes.ExitCode -ne 0) {
        throw "git add 失败（退出码 $($addRes.ExitCode)）。"
    }

    $commitRes = Invoke-GitSafe -GitExe $gitExe -GitArgs @('commit', '-m', $Message)
    $commitRes.Output | ForEach-Object { if ($_) { Write-Output $_ } }
    if ($commitRes.ExitCode -ne 0) {
        throw "git commit 失败（退出码 $($commitRes.ExitCode)）。"
    }

    $pushRes = Invoke-GitSafe -GitExe $gitExe -GitArgs @('push', 'origin', 'main')
    $pushRes.Output | ForEach-Object { if ($_) { Write-Output $_ } }
    if ($pushRes.ExitCode -ne 0) {
        throw "git push 失败（退出码 $($pushRes.ExitCode)）。"
    }

    Write-Output "推送成功！GitHub Actions 将在约 1 分钟内完成部署。"
} finally {
    Pop-Location
}
