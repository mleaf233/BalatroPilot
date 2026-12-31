$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path $PSScriptRoot)
if (-not [Environment]::Is64BitOperatingSystem) { throw 'Windows x64 required' }
$tools = New-Item -ItemType Directory -Path .tools -Force
$uv = Join-Path $tools.FullName 'uv.exe'
if (-not (Test-Path -LiteralPath $uv)) {
    $wheel = Join-Path $tools.FullName 'uv.zip'
    $url = 'https://files.pythonhosted.org/packages/af/05/c16e2b9369d440e3c85439257bd679c3a92bdd248015238a8848941828f6/uv-0.7.13-py3-none-win_amd64.whl'
    curl.exe -fL --proto '=https' --retry 2 --connect-timeout 20 --max-time 600 -o $wheel $url
    if ($LASTEXITCODE -ne 0 -or (Get-FileHash -LiteralPath $wheel).Hash -ne '8c0c29a2089ff9011d6c3abccd272f3ee6d0e166dae9e5232099fd83d26104d9') { throw 'uv download failed' }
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
$env:UV_HTTP_TIMEOUT = '180'
for ($attempt=1; $attempt -le 3; $attempt++) {
    & $uv sync --frozen --python 3.12 --extra jimbomind --no-dev
    if ($LASTEXITCODE -eq 0) { exit 0 }
    Start-Sleep -Seconds 2
}
exit 1
