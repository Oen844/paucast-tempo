# Paucast Music (Android · fork de Tempo)

Fork mínimo de [**Tempo**](https://github.com/CappielloAntonio/tempo) (`3.9.0`, licencia **GPL-3.0** de Antonio Cappiello) adaptado para **Paucast Music**.

## Cambios respecto a Tempo 3.9.0

- `app/build.gradle`: `applicationId` propio (`net.paucast.tempo`), `versionName` `3.9.0-paucast.1`, propiedades `PAUCAST_SERVER_URL` / `PAUCAST_SERVER_NAME` y flag `ENABLE_GITHUB_UPDATER = false`.
- `ServerSignupDialog.java`: pre-rellena el nombre y la dirección del servidor por defecto y pone el foco en el campo de usuario.
- `Github.java` y `UpdateUtil.java`: redirigido a `Oen844/paucast-tempo` y desactivado el aviso de actualización del Tempo original para evitar sobrescribir la instalación.
- `res/values/strings.xml`: nombre visible **Paucast Music**.
- `.github/workflows/github_release.yml`: compilación manual (`workflow_dispatch`) o por tag (`v*`) del flavor `tempo` (Android Auto, Chromecast y ExoPlayer/FFmpeg) con firma opcional y fichero `.sha256`.

## Cómo generar tu keystore una sola vez (en local)

```bash
keytool -genkeypair -v -keystore paucast-tempo.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias paucast
```

> Guarda una copia segura de `paucast-tempo.jks` y sus contraseñas. Sin él, Android no permitirá actualizar futuras versiones encima de la app instalada.

En GitHub → **Settings → Secrets and variables → Actions**, añade:

- `KEYSTORE_BASE64`: salida en Base64 de `paucast-tempo.jks` (en PowerShell: `[Convert]::ToBase64String([IO.File]::ReadAllBytes("paucast-tempo.jks"))`).
- `KEYSTORE_PASSWORD`: contraseña del keystore.
- `KEY_ALIAS_GITHUB`: `paucast`.
- `KEY_PASSWORD_GITHUB`: contraseña de la clave (normalmente la misma).

Opcionalmente, en **Variables**, define `PAUCAST_SERVER_URL` y `PAUCAST_SERVER_NAME`.

## Compilar en local con Docker (sin GitHub Actions)

Si no quieres usar GitHub Actions ni instalar Android Studio/Java:

```powershell
# Genera el keystore si no existe, compila, firma, verifica y limpia todo al terminar (~4 GB recuperados)
.\build-apk.ps1 -Cleanup
```

El script guarda `paucast-tempo.jks` y `keystore.txt` fuera de Git en `Desktop\paucast-android-keys\`. **Haz copia de seguridad de esa carpeta**: sin el keystore no podrás actualizar futuras versiones sobre la app instalada.

## Compilar con GitHub Actions y publicar en Paucast

1. Ve a **Actions → Build Paucast Tempo APK → Run workflow**.
2. Descarga el artefacto `paucast-tempo-apk` (`PaucastMusic-tempo.apk` + `.sha256`).
3. Súbelo en **Paucast → Administración → Conexión y Sistema → App Android (Paucast · Tempo)**.
4. Los usuarios con sesión iniciada podrán descargarlo desde **Instalar app** o **Conectar otra app de música**.

## Licencia

Este proyecto mantiene íntegramente la licencia **GNU General Public License v3.0 (GPL-3.0)** del proyecto original [Tempo](https://github.com/CappielloAntonio/tempo). Consulta [`LICENSE`](LICENSE).
