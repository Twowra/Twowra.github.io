[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SourcePath,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9]+(?:-[a-z0-9]+)*$')]
    [string]$Slug,

    [ValidateSet('动画漫谈', '技术笔记', '随笔')]
    [string]$Category = '技术笔记',

    [switch]$Draft,

    [switch]$SanitizePaths
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $SourcePath)) {
    throw "找不到源文件：$SourcePath"
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$bundleDir = Join-Path $repoRoot ("content\post\" + $Slug)
$destPath = Join-Path $bundleDir "index.md"
New-Item -ItemType Directory -Force -Path $bundleDir | Out-Null

$raw = [System.IO.File]::ReadAllText($SourcePath, [System.Text.Encoding]::UTF8)
$sourceDir = Split-Path -Parent $SourcePath
$baseName = [System.IO.Path]::GetFileNameWithoutExtension($SourcePath)

$title = $baseName
$dateStr = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssK")
$tags = @()
$body = $raw

# 解析 YAML frontmatter（如果存在）
if ($raw -match '(?s)\A---\r?\n(.*?)\r?\n---\r?\n(.*)$') {
    $yaml = $matches[1]
    $body = $matches[2]

    if ($yaml -match '(?m)^title:\s*(.+?)\s*$') {
        $title = $matches[1].Trim().Trim('"').Trim("'")
    }
    if ($yaml -match '(?m)^(?:created|date):\s*(\d{4}-\d{2}-\d{2})\s*$') {
        $dateStr = $matches[1] + "T00:00:00+08:00"
    }
    $tagSection = [regex]::Match($yaml, '(?ms)^tags:\s*\r?\n((?:\s+-\s+.+\r?\n?)+)')
    if ($tagSection.Success) {
        $tags = @($tagSection.Groups[1].Value -split '\r?\n' | ForEach-Object {
            if ($_ -match '^\s+-\s+(.+?)\s*$') { $matches[1].Trim().Trim('"').Trim("'") }
        } | Where-Object { $_ })
    }
}

# 去除正文开头与标题重复的一级标题
$body = $body.TrimStart("`r", "`n")
if ($body -match '(?s)\A#\s+([^\r\n]+)\r?\n+(.*)$') {
    $body = $matches[2]
}

# 复制正文引用的本地相对图片至 Page Bundle 目录
$imgMatches = [regex]::Matches($body, '!\[[^\]]*\]\(([^)\s"]+)(?:\s+"[^"]*")?\)')
foreach ($m in $imgMatches) {
    $imgRef = $m.Groups[1].Value
    if ($imgRef -notmatch '^(?:https?:)?//|^/') {
        $cand = Join-Path $sourceDir $imgRef
        if (Test-Path -LiteralPath $cand) {
            $leaf = Split-Path -Leaf $cand
            Copy-Item -LiteralPath $cand -Destination (Join-Path $bundleDir $leaf) -Force
            $body = $body.Replace($imgRef, $leaf)
        }
    }
}

# 个人路径检测与可选脱敏
$userPathPattern = '[A-Za-z]:\\Users\\[^\s`"\)\]]+'
$foundPaths = [regex]::Matches($body, $userPathPattern)
if ($foundPaths.Count -gt 0) {
    Write-Warning "检测到 $($foundPaths.Count) 处本机个人路径："
    $foundPaths | ForEach-Object { Write-Warning "  -> $($_.Value)" }
    if ($SanitizePaths) {
        $body = [regex]::Replace($body, $userPathPattern, '<你的本地路径>')
        Write-Host "已通过 -SanitizePaths 自动脱敏上述路径。" -ForegroundColor Yellow
    } else {
        Write-Warning "如不想暴露本机路径，可加上 -SanitizePaths 参数或手动编辑 $destPath。"
    }
}

$safeTitle = $title.Replace("'", "''")
$safeCat = $Category.Replace("'", "''")
$draftVal = if ($Draft) { 'true' } else { 'false' }
$tagLiteral = if ($tags.Count -gt 0) {
    ($tags | ForEach-Object { "'" + ($_.Replace("'", "''")) + "'" }) -join ', '
} else {
    ''
}

$out = @"
+++
title = '$safeTitle'
slug = '$Slug'
date = $dateStr
draft = $draftVal
categories = ['$safeCat']
tags = [$tagLiteral]
description = ''
+++

$($body.TrimStart("`r", "`n"))
"@

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($destPath, $out, $utf8NoBom)
Write-Host "已导入文章至：$destPath" -ForegroundColor Green