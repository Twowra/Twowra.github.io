[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9]+(?:-[a-z0-9]+)*$')]
    [string]$Slug,

    [string]$Title = '',

    [ValidateSet('动画漫谈', '技术笔记', '随笔')]
    [string]$Category = '动画漫谈',

    [string[]]$Tags = @(),

    [switch]$Open
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$bundleDir = Join-Path $repoRoot ("content\post\" + $Slug)
$indexPath = Join-Path $bundleDir "index.md"

if (Test-Path $indexPath) {
    throw "文章已存在：$indexPath"
}

if ([string]::IsNullOrWhiteSpace($Title)) {
    $Title = $Slug
}

New-Item -ItemType Directory -Force -Path $bundleDir | Out-Null

$dateStr = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssK")
$tagLiteral = if ($Tags.Count -gt 0) {
    ($Tags | ForEach-Object { "'" + ($_.Replace("'", "''")) + "'" }) -join ', '
} else {
    ''
}
$safeTitle = $Title.Replace("'", "''")
$safeCat = $Category.Replace("'", "''")

$content = @"
+++
title = '$safeTitle'
slug = '$Slug'
date = $dateStr
draft = true
categories = ['$safeCat']
tags = [$tagLiteral]
description = ''
image = ''
+++

"@

$utf8Bom = New-Object System.Text.UTF8Encoding($true)
[System.IO.File]::WriteAllText($indexPath, $content, $utf8Bom)
Write-Host "已创建文章草稿：$indexPath" -ForegroundColor Green

if ($Open) {
    Invoke-Item $indexPath
}