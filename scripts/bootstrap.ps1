$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path $PSScriptRoot)
if (-not [Environment]::Is64BitOperatingSystem) { throw 'Windows x64 required' }
$tools = New-Item -ItemType Directory -Path .tools -Force
$env:UV_CACHE_DIR = Join-Path $tools.FullName 'cache'
$mirror = $null
if ($env:BP_MIRROR -eq 'cn') {
    $mirror = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'mirrors.json') -Raw | ConvertFrom-Json
}
$uv = Join-Path $tools.FullName 'uv.exe'
if (-not (Test-Path -LiteralPath $uv)) {
    if ($env:BP_LAUNCHER -eq '1') { Write-Output 'BP_UV' }
    $wheel = Join-Path $tools.FullName 'uv.zip'
    $url = 'https://files.pythonhosted.org/packages/af/05/c16e2b9369d440e3c85439257bd679c3a92bdd248015238a8848941828f6/uv-0.7.13-py3-none-win_amd64.whl'
    $hash = '8c0c29a2089ff9011d6c3abccd272f3ee6d0e166dae9e5232099fd83d26104d9'
    function Get-UvWheel([string]$source, [int]$retries) {
        curl.exe -fsSL --proto '=https' --retry $retries --connect-timeout 15 --speed-limit 1024 --speed-time 30 --max-time 600 -o $wheel $source
        return ($LASTEXITCODE -eq 0 -and (Get-FileHash -LiteralPath $wheel).Hash -eq $hash)
    }
    $verified = $mirror -and (Get-UvWheel ($url.Replace('https://files.pythonhosted.org/', $mirror.pypi)) 0)
    if (-not $verified) {
        if ($mirror -and $env:BP_LAUNCHER -eq '1') { Write-Output 'BP_FALLBACK' }
        if (-not (Get-UvWheel $url 2)) { throw 'uv download failed' }
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($wheel)
    try {
        $entry = $zip.Entries | Where-Object Name -eq 'uv.exe'
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, "$uv.tmp", $true)
        Move-Item -LiteralPath "$uv.tmp" -Destination $uv
    } finally { $zip.Dispose() }
}
$env:UV_PROJECT_ENVIRONMENT = Join-Path $tools.FullName 'player'
$env:UV_PYTHON_INSTALL_DIR = Join-Path $tools.FullName 'python'
$env:UV_LINK_MODE = 'copy'
if ($env:BP_LAUNCHER -eq '1') { Write-Output 'BP_ENV' }
$sync = @('sync', '--frozen', '--python', '3.12', '--extra', 'jimbomind', '--no-dev')
if ($mirror) {
    # Frozen installs use absolute wheel URLs. Keep the original lockfile and all hashes intact.
    $project = New-Item -ItemType Directory -Path (Join-Path $tools.FullName ([guid]::NewGuid().ToString()))
    $originalMirror = $env:UV_PYTHON_INSTALL_MIRROR
    try {
        Copy-Item -LiteralPath 'pyproject.toml' -Destination $project.FullName
        $lock = [IO.File]::ReadAllText((Resolve-Path -LiteralPath 'uv.lock').Path)
        $lock = $lock.Replace('https://files.pythonhosted.org/', $mirror.pypi)
        $lock = $lock.Replace('https://download-r2.pytorch.org/whl/', $mirror.pytorch)
        [IO.File]::WriteAllText((Join-Path $project.FullName 'uv.lock'), $lock)
        $env:UV_PYTHON_INSTALL_MIRROR = $mirror.github + 'https://github.com/astral-sh/python-build-standalone/releases/download'
        $env:UV_HTTP_TIMEOUT = '45'
        & $uv @sync --directory $project.FullName
        if ($LASTEXITCODE -eq 0) { exit 0 }
        if ($env:BP_LAUNCHER -eq '1') { Write-Output 'BP_FALLBACK' }
        Write-Warning 'Mirror unavailable. Retrying with original sources.'
    } finally {
        $env:UV_PYTHON_INSTALL_MIRROR = $originalMirror
        Remove-Item -LiteralPath (Join-Path $project.FullName 'uv.lock'), (Join-Path $project.FullName 'pyproject.toml') -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $project.FullName -ErrorAction SilentlyContinue
    }
}
$env:UV_HTTP_TIMEOUT = '180'
for ($attempt=1; $attempt -le 3; $attempt++) {
    & $uv @sync
    if ($LASTEXITCODE -eq 0) { exit 0 }
    if ($attempt -lt 3) {
        if ($env:BP_LAUNCHER -eq '1') { Write-Output 'BP_RETRY' }
        Start-Sleep -Seconds 2
    }
}
exit 1
