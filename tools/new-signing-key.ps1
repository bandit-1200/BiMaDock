# Erzeugt einmalig das Schlüsselpaar, mit dem Updates signiert werden (ECDSA P-256).
# Der private Schlüssel landet in %USERPROFILE%\.bimadock\update-signing-key.pem und gehört NIE ins Repo oder in den Vault.
# Sicherung: Inhalt der Datei im Passwort-Manager ablegen. Ohne ihn nimmt kein Dock mehr Updates an.
# Ausgabe: öffentlicher Schlüssel (Base64) für UpdateSignature.PublisherKey.
# Aufruf: .\tools\new-signing-key.ps1
$ErrorActionPreference = 'Stop'
$keyFile = Join-Path $env:USERPROFILE '.bimadock\update-signing-key.pem'
if (Test-Path $keyFile) { throw "Es gibt schon einen Schlüssel: $keyFile. Nicht überschreiben, sonst passen alte Docks nicht mehr." }

New-Item -ItemType Directory -Force (Split-Path $keyFile) | Out-Null
$ecdsa = [System.Security.Cryptography.ECDsa]::Create([System.Security.Cryptography.ECCurve+NamedCurves]::nistP256)
try {
    Set-Content $keyFile $ecdsa.ExportPkcs8PrivateKeyPem() -Encoding ascii -NoNewline
    Write-Host "Privater Schlüssel: $keyFile (jetzt im Passwort-Manager sichern)"
    Write-Host "Öffentlicher Schlüssel:"
    [Convert]::ToBase64String($ecdsa.ExportSubjectPublicKeyInfo())
}
finally {
    $ecdsa.Dispose()
}
