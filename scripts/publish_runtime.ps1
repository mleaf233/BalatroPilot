param(
    [string]$Tag = 'runtime-v1',
    [string]$Repository = 'mleaf233/BalatroPilot'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root

$manifestPath = Join-Path $root "runtime/$Tag.json"
if (-not (Test-Path -LiteralPath $manifestPath)) {
    throw "运行时清单不存在：$manifestPath"
}
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$assets = @(
    'jimbomind-v2-win-x64.zip',
    'u33550-win-x64.zip'
)
foreach ($asset in $assets) {
    $path = Join-Path $root "dist/$Tag/$asset"
    if (-not (Test-Path -LiteralPath $path)) {
        throw "缺少 Release 文件：$path。请先运行 scripts/package_runtime.py。"
    }
    $actual = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
    $expected = $manifest.$asset
    if (-not $expected -or $actual -ne $expected.ToLowerInvariant()) {
        throw "SHA-256 与 $manifestPath 不一致：$asset。请重新打包并检查清单。"
    }
}

gh auth status
if ($LASTEXITCODE -ne 0) {
    throw "GitHub CLI 未登录。请先使用有 $Repository 发布权限的账户运行 gh auth login。"
}

gh release create $Tag `
    (Join-Path $root "dist/$Tag/$($assets[0])") `
    (Join-Path $root "dist/$Tag/$($assets[1])") `
    --repo $Repository `
    --title "Windows model runtimes $Tag" `
    --notes "Prebuilt Windows x64 runtime archives for BalatroPilot model setup. SHA-256 values are recorded in runtime/$Tag.json."
if ($LASTEXITCODE -ne 0) {
    throw "Release 创建失败。若标签 $Tag 已存在，请先确认现有 Release 内容，再决定是否更新。"
}
