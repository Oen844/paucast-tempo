param(
    [string]$ServerUrl = "https://music.paucast.net",
    [string]$ServerName = "Paucast Music",
    [string]$KeysDir = (Join-Path ([Environment]::GetFolderPath("Desktop")) "paucast-android-keys"),
    [string]$OutDir = "",
    [switch]$Cleanup
)

$ErrorActionPreference = "Stop"
$RepoDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $OutDir) { $OutDir = Join-Path $RepoDir "dist" }
$ImageTag = "paucast-tempo-builder:35"
$CacheVol = "paucast_gradle_cache"
$KeystorePath = Join-Path $KeysDir "paucast-tempo.jks"
$CredsPath = Join-Path $KeysDir "keystore.txt"
$KeyAlias = "paucast"

New-Item -ItemType Directory -Force -Path $KeysDir, $OutDir | Out-Null

Write-Host "==> 1/5 Construyendo imagen Docker ($ImageTag)..." -ForegroundColor Cyan
docker build -f (Join-Path $RepoDir "Dockerfile.build") -t $ImageTag $RepoDir
if ($LASTEXITCODE -ne 0) { throw "Falló docker build de $ImageTag" }

Write-Host "==> 2/5 Comprobando keystore en $KeysDir..." -ForegroundColor Cyan
if (-not (Test-Path $KeystorePath)) {
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $bytes = New-Object byte[] 24
    $rng.GetBytes($bytes)
    $password = [Convert]::ToBase64String($bytes) -replace '[^A-Za-z0-9]', 'A'
    if ($password.Length -lt 20) { $password = $password.PadRight(20, '9') }
    $password = $password.Substring(0, 24)
    $rng.Dispose()

    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($CredsPath, "KEYSTORE_FILE=paucast-tempo.jks`nKEY_ALIAS=$KeyAlias`nKEYSTORE_PASSWORD=$password`nKEY_PASSWORD=$password`n", $utf8NoBom)

    docker run --rm -v "${KeysDir}:/keys" -e KS_PASS="$password" -e KS_ALIAS="$KeyAlias" $ImageTag `
        keytool -genkeypair -v -keystore /keys/paucast-tempo.jks `
        -keyalg RSA -keysize 2048 -validity 10000 -alias "$KeyAlias" `
        -storepass "$password" -keypass "$password" `
        -dname "CN=Paucast Music, O=Paucast, C=ES"
    if ($LASTEXITCODE -ne 0) { throw "Falló keytool" }
    Write-Host "Keystore creado en $KeystorePath (guarda copia de toda la carpeta $KeysDir)." -ForegroundColor Yellow
} else {
    $creds = @{}
    Get-Content $CredsPath | ForEach-Object {
        if ($_ -match '^([^=]+)=(.*)$') { $creds[$matches[1]] = $matches[2] }
    }
    $password = $creds["KEYSTORE_PASSWORD"]
    if ($creds["KEY_ALIAS"]) { $KeyAlias = $creds["KEY_ALIAS"] }
    if (-not $password) { throw "No se encontró KEYSTORE_PASSWORD en $CredsPath" }
}

Write-Host "==> 3/5 Compilando assembleTempoRelease en Docker..." -ForegroundColor Cyan
$envBuild = @(
    "-e", "KS_PASS=$password",
    "-e", "KS_ALIAS=$KeyAlias",
    "-e", "PAUCAST_SERVER_URL=$ServerUrl",
    "-e", "PAUCAST_SERVER_NAME=$ServerName"
)
$buildCmd = @'
set -euo pipefail
sed -i 's/\r$//' ./gradlew
chmod +x ./gradlew
./gradlew --no-daemon assembleTempoRelease \
  -PPAUCAST_SERVER_URL="$PAUCAST_SERVER_URL" \
  -PPAUCAST_SERVER_NAME="$PAUCAST_SERVER_NAME"
UNSIGNED=$(find app/build/outputs/apk/tempo/release -name '*-unsigned.apk' | head -n 1)
if [ -z "$UNSIGNED" ]; then
  echo "No se encontró APK unsigned en app/build/outputs/apk/tempo/release" >&2
  exit 1
fi
zipalign -f -p 4 "$UNSIGNED" /tmp/aligned.apk
apksigner sign \
  --ks /keys/paucast-tempo.jks \
  --ks-key-alias "$KS_ALIAS" \
  --ks-pass "env:KS_PASS" \
  --key-pass "env:KS_PASS" \
  --out /out/PaucastMusic-tempo.apk \
  /tmp/aligned.apk
rm -f /tmp/aligned.apk
apksigner verify --verbose --print-certs /out/PaucastMusic-tempo.apk
aapt2 dump badging /out/PaucastMusic-tempo.apk | grep -E "^(package:|application-label:|sdkVersion:|targetSdkVersion:)" || true
sha256sum /out/PaucastMusic-tempo.apk | tee /out/PaucastMusic-tempo.apk.sha256
ls -lh /out/PaucastMusic-tempo.apk
'@ -replace "`r`n", "`n"

docker run --rm `
    -v "${RepoDir}:/workspace" `
    -v "${KeysDir}:/keys:ro" `
    -v "${OutDir}:/out" `
    -v "${CacheVol}:/gradle-cache" `
    @envBuild `
    $ImageTag bash -c $buildCmd
if ($LASTEXITCODE -ne 0) { throw "Falló la compilación/firma del APK" }

Write-Host "==> 4/5 APK listo en $OutDir\PaucastMusic-tempo.apk" -ForegroundColor Green

if ($Cleanup) {
    Write-Host "==> 5/5 Limpiando imagen builder, volumen Gradle y carpeta app/build..." -ForegroundColor Cyan
    Remove-Item -Recurse -Force (Join-Path $RepoDir "app\build") -ErrorAction SilentlyContinue
    Remove-Item -Recurse -Force (Join-Path $RepoDir ".gradle") -ErrorAction SilentlyContinue
    Remove-Item -Recurse -Force (Join-Path $RepoDir "build") -ErrorAction SilentlyContinue
    docker volume rm -f $CacheVol | Out-Null
    docker rmi -f $ImageTag | Out-Null
    Write-Host "Limpieza completada." -ForegroundColor Green
}
