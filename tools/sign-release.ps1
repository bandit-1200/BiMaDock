# Signiert den Installer eines GitHub-Releases mit dem privaten Schlüssel des Herausgebers und lädt die .sig hoch.
# Ohne .sig installieren Docks ab der Signaturprüfung das Update nicht (alte Versionen ohne Prüfung schon).
# Ablauf: tools\release.ps1 -> GitHub baut das Release -> dieses Skript (wartet, bis der Installer da ist).
# Voraussetzung: gh angemeldet (gh auth login), Schlüssel aus tools\new-signing-key.ps1.
# Aufruf aus dem Repo-Stamm: .\tools\sign-release.ps1 [-Version 26.12.0]
param([string]$Version)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$repo = 'bandit-1200/BiMaDock'
$keyFile = Join-Path $env:USERPROFILE '.bimadock\update-signing-key.pem'
if (-not (Test-Path $keyFile)) { throw "Privater Schlüssel fehlt: $keyFile (aus dem Passwort-Manager wiederherstellen)." }

if (-not $Version) {
    [xml]$props = Get-Content (Join-Path $root 'Directory.Build.props')
    $Version = ($props.Project.PropertyGroup | Where-Object { $_.Version } | Select-Object -First 1).Version
}
$tag = "v$Version"
$asset = "BiMaDock2-Setup-$Version.exe"

gh auth status *> $null
if ($LASTEXITCODE) { throw 'gh ist nicht angemeldet. Erst: gh auth login' }

Write-Host "Warte auf $asset im Release $tag ..."
$deadline = (Get-Date).AddMinutes(30)
while ($true) {
    $names = gh release view $tag -R $repo --json assets --jq '.assets[].name' 2>$null
    if ($names -contains $asset) { break }
    if ((Get-Date) -gt $deadline) { throw "Nach 30 Minuten kein $asset im Release $tag." }
    Start-Sleep 20
}

$work = Join-Path ([IO.Path]::GetTempPath()) "BiMaDock2-Sign-$Version"
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item -ItemType Directory $work | Out-Null
try {
    gh release download $tag -R $repo -p $asset -D $work
    if ($LASTEXITCODE) { throw 'Download fehlgeschlagen.' }
    $setup = Join-Path $work $asset

    # Gleicher Text wie UpdateSignature.Payload: "<Dateiname>\n<SHA-256 hex groß>".
    $hash = (Get-FileHash $setup -Algorithm SHA256).Hash.ToUpperInvariant()
    $payload = [Text.Encoding]::UTF8.GetBytes("$asset`n$hash")

    $ecdsa = [Security.Cryptography.ECDsa]::Create()
    try {
        $ecdsa.ImportFromPem((Get-Content $keyFile -Raw))
        $signature = $ecdsa.SignData($payload, [Security.Cryptography.HashAlgorithmName]::SHA256)

        # Gegenprobe mit dem öffentlichen Schlüssel, der im Dock eingebaut ist.
        $source = Get-Content (Join-Path $root 'src\BiMaDock.Core\Updates\UpdateSignature.cs') -Raw
        $publicKey = [regex]::Match($source, 'PublisherKey\s*=\s*"([^"]+)"').Groups[1].Value
        $check = [Security.Cryptography.ECDsa]::Create()
        $check.ImportSubjectPublicKeyInfo([Convert]::FromBase64String($publicKey), [ref]0)
        if (-not $check.VerifyData($payload, $signature, [Security.Cryptography.HashAlgorithmName]::SHA256)) {
            throw 'Schlüssel passt nicht zum öffentlichen Schlüssel im Dock (UpdateSignature.PublisherKey).'
        }
        $check.Dispose()
    }
    finally {
        $ecdsa.Dispose()
    }

    $sigFile = "$setup.sig"
    Set-Content $sigFile ([Convert]::ToBase64String($signature)) -Encoding ascii -NoNewline
    gh release upload $tag $sigFile -R $repo --clobber
    if ($LASTEXITCODE) { throw 'Hochladen fehlgeschlagen.' }
    Write-Host "Signiert: $asset (SHA-256 $hash), $asset.sig hochgeladen."
}
finally {
    Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
}
