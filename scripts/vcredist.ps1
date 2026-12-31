# Run only after the player agrees to install the Microsoft runtime.
param([switch]$CheckOnly)
$ErrorActionPreference = 'Stop'
function Test-VcRuntime {
    foreach ($dll in 'vcruntime140.dll', 'vcruntime140_1.dll', 'msvcp140.dll') {
        if (-not (Test-Path -LiteralPath (Join-Path ([Environment]::SystemDirectory) $dll) -PathType Leaf)) {
            return $false
        }
    }
    return $true
}
if (Test-VcRuntime) { exit 0 }
if ($CheckOnly) { exit 1 }

$dir = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()))
$file = Join-Path $dir.FullName 'vc_redist.x64.exe'
try {
    curl.exe -fsSL --proto '=https' --retry 2 --connect-timeout 15 --max-time 600 -o $file https://aka.ms/vc14/vc_redist.x64.exe
    if ($LASTEXITCODE -ne 0) { throw 'VC++ download failed' }
    $signature = Get-AuthenticodeSignature -LiteralPath $file
    if ($signature.Status -ne 'Valid' -or
        $signature.SignerCertificate.GetNameInfo('SimpleName', $false) -ne 'Microsoft Corporation' -or
        (Get-Item -LiteralPath $file).VersionInfo.ProductName -notlike 'Microsoft Visual C++*Redistributable*x64*') {
        throw 'Unexpected Microsoft VC++ installer or invalid signature'
    }
    if ($env:BP_LAUNCHER -eq '1') { Write-Output 'BP_VC_INSTALL' }
    $installer = Start-Process -FilePath $file -ArgumentList '/install','/norestart' -Wait -PassThru
    if ($installer.ExitCode -in 3010,1641) { exit 3010 }
    if ($installer.ExitCode -notin 0,1638 -or -not (Test-VcRuntime)) {
        throw "VC++ setup incomplete ($($installer.ExitCode))"
    }
} finally {
    Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $dir.FullName -ErrorAction SilentlyContinue
}
