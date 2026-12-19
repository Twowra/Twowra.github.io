[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$OutputEncoding = [System.Text.Encoding]::UTF8
$repoRoot = Split-Path -Parent $PSScriptRoot
$issues = New-Object System.Collections.Generic.List[string]

$rules = @(
    @{ Name = '本机用户路径'; Pattern = '[A-Za-z]:\\Users\\|/Users/[A-Za-z0-9._-]+/|/home/[A-Za-z0-9._-]+/' },
    @{ Name = '疑似密钥或令牌'; Pattern = 'ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{16,}|AKIA[0-9A-Z]{16}|BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY' },
    @{ Name = '内网私有IP'; Pattern = '\b192\.168\.\d{1,3}\.\d{1,3}\b|\b10\.\d{1,3}\.\d{1,3}\.\d{1,3}\b' },
    @{ Name = '个人邮箱地址'; Pattern = '(?i)(?<![A-Za-z0-9._%+-])(?!tsutsukakushisuki@outlook\.com\b)[A-Za-z0-9._%+-]+@(?!users\.noreply\.github\.com\b)(?!example\.com\b)[A-Za-z0-9.-]+\.[A-Za-z]{2,}' }
)

Write-Output "[1/2] 扫描仓库源码与文章中的隐私/敏感信息..."
$files = Get-ChildItem -Path $repoRoot -Recurse -File | Where-Object {
    $_.FullName -notmatch '\\(\.git|themes|public|resources)\\' -and
    $_.Name -ne 'security-check.ps1' -and
    $_.Extension -in @('.md', '.toml', '.yaml', '.yml', '.html', '.scss', '.css', '.js', '.ps1', '.bat', '.txt', '.json')
}

foreach ($f in $files) {
    $rel = $f.FullName.Substring($repoRoot.Length).TrimStart('\')
    foreach ($r in $rules) {
        $hits = Select-String -Path $f.FullName -Pattern $r.Pattern -ErrorAction SilentlyContinue
        foreach ($h in $hits) {
            $issues.Add("[$($r.Name)] ${rel}:$($h.LineNumber) -> $($h.Line.Trim())")
        }
    }
}

Write-Output "[2/2] 扫描图片中的 GPS 定位元数据..."
Add-Type -AssemblyName System.Drawing
$imgFiles = Get-ChildItem -Path (Join-Path $repoRoot "content"), (Join-Path $repoRoot "assets") -Recurse -File -Include *.jpg,*.jpeg,*.png,*.bmp,*.tiff -ErrorAction SilentlyContinue
foreach ($imgFile in $imgFiles) {
    try {
        $img = [System.Drawing.Image]::FromFile($imgFile.FullName)
        $gpsProps = @($img.PropertyItems | Where-Object { $_.Id -lt 0x0020 })
        if ($gpsProps.Count -gt 0) {
            $rel = $imgFile.FullName.Substring($repoRoot.Length).TrimStart('\')
            $issues.Add("[图片EXIF定位] $rel 包含 $($gpsProps.Count) 项 GPS 属性，请重新压缩清除")
        }
        $img.Dispose()
    } catch {
        # Ignore non-GDI+ readable files
    }
}

if ($issues.Count -gt 0) {
    Write-Output "发现 $($issues.Count) 项潜在安全或隐私风险："
    foreach ($i in $issues) { Write-Output "  - $i" }
    exit 1
} else {
    Write-Output "安全体检通过：未发现本机路径、个人邮箱、密钥、内网 IP 或图片 GPS 定位信息。"
    exit 0
}