<#
.SYNOPSIS
    Claude + HA: conecta Claude Desktop con el servidor MCP de Home Assistant en tu red local.
    Claude + HA: connects Claude Desktop to the Home Assistant MCP server on your local network.

.DESCRIPTION
    ES: Instalador idempotente y bilingüe (español/inglés). Ver README.md.
    EN: Idempotent, bilingual (Spanish/English) installer. See README.en.md.

.PARAMETER Lang
    es | en. Si no se indica, se detecta el idioma de Windows y se ofrece elegir.
    es | en. If omitted, the Windows language is detected and a choice is offered.

.PARAMETER WorkDir
    Directorio de trabajo / Working directory. Default: C:\mainmind\ClaudeHA

.PARAMETER Name
    Nombre corto de la instancia (p. ej. casa, apartamento). Con -Url, configura solo esa instancia.
    Short instance name (e.g. home). With -Url, configures only that instance.

.PARAMETER Url
    URL de Home Assistant (p. ej. http://192.168.1.10:8123). / Home Assistant URL.

.PARAMETER Remove
    Nombre(s) de instancia(s) a quitar de la configuración. / Instance name(s) to remove.

.PARAMETER ClaudeConfigPath
    Ruta(s) exacta(s) del claude_desktop_config.json. Si se indica, solo se tocan esas.
    Exact config path(s); when given, only those are edited.

.PARAMETER SkipChecks
    No hace peticiones a Home Assistant ni prueba el puente. / No requests to Home Assistant, no bridge test.

.PARAMETER Force
    Reescribe las entradas y reinstala mcp-remote aunque estén al día. / Rewrites entries and reinstalls mcp-remote.

.EXAMPLE
    .\Install-ClaudeHA.ps1
.EXAMPLE
    .\Install-ClaudeHA.ps1 -Lang es -Name casa -Url http://192.168.1.10:8123
.EXAMPLE
    .\Install-ClaudeHA.ps1 -Remove casa
#>
[CmdletBinding()]
param(
    [ValidateSet('es', 'en')]
    [string]$Lang,
    [string]$WorkDir = 'C:\mainmind\ClaudeHA',
    [string]$Name,
    [string]$Url,
    [string[]]$Remove,
    [string[]]$ClaudeConfigPath,
    [switch]$SkipChecks,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.0.0'
$NodeDir  = Join-Path $WorkDir 'node'
$ProxyJs  = Join-Path $NodeDir 'node_modules\mcp-remote\dist\proxy.js'
$AuthEnv  = 'HA_AUTH'
$HeaderArg = 'Authorization:${' + $AuthEnv + '}'   # mcp-remote sustituye la variable / mcp-remote expands it

# TLS 1.2 para PowerShell 5.1 / TLS 1.2 for PowerShell 5.1
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

# ---------------------------------------------------------------------------
# Textos / Strings
# ---------------------------------------------------------------------------
$Strings = @{
  es = @{
    Subtitle      = 'Conecta Claude Desktop con Home Assistant (MCP en red local)'
    ForceMode     = 'Modo -Force: se reescriben las entradas y se reinstala mcp-remote'
    Done          = 'Hecho'
    Skipped       = 'Omitido'
    Yes           = 'S'
    No            = 'N'
    S1            = '1. Directorio de trabajo: {0}'
    S1Name        = '1. Directorio'
    Exists        = 'Ya existe'
    Created       = 'Creado'
    S2            = '2. Node.js'
    S2Name        = '2. Node.js'
    NodeFound     = 'Node.js {0} en {1}'
    NodeMissing   = 'Node.js no está instalado. Hace falta para el puente mcp-remote.'
    NodeAsk       = '¿Instalarlo ahora con winget (Node.js LTS)? (S/N)'
    NodeNoWinget  = 'winget no está disponible. Instala Node.js LTS desde https://nodejs.org y vuelve a ejecutar el script.'
    NodeInstalling = 'Instalando Node.js LTS con winget...'
    NodeFail      = 'Node.js sigue sin encontrarse tras la instalación. Cierra esta consola, abre otra y vuelve a ejecutar el script.'
    NodeStopped   = 'Instalación detenida: sin Node.js no se puede continuar.'
    NodeInstalled = 'Instalado'
    NpmMissing    = 'No se encuentra npm.cmd junto a node.exe ({0})'
    S3            = '3. mcp-remote (en {0})'
    S3Name        = '3. mcp-remote'
    McpUpToDate   = 'Ya instalado y al día: {0}'
    McpNoCheck    = 'Instalado: {0} (no se pudo consultar la última versión)'
    McpInstalling = 'Instalando mcp-remote {0}...'
    McpUpdating   = 'Actualizando mcp-remote {0} -> {1}...'
    McpFail       = 'npm install falló (código {0}): {1}'
    McpNoProxy    = 'La instalación no dejó {0}. ¿Ha cambiado la estructura del paquete?'
    McpDone       = 'mcp-remote {0}'
    S4            = '4. Configuración de Claude Desktop'
    S4Name        = '4. Config Claude'
    CfgFile       = 'Fichero: {0}'
    CfgNone       = 'No se encontró ningún claude_desktop_config.json; se creará en {0}'
    CfgMulti      = 'Hay {0} ficheros de configuración de Claude: se actualizan todos (la app solo lee uno)'
    CfgBadJson    = 'claude_desktop_config.json no es JSON válido. Corrígelo a mano o restaura una copia .bak: {0}'
    CfgExisting   = 'Instancias de Home Assistant ya configuradas:'
    CfgNoExisting = 'No hay ninguna instancia de Home Assistant configurada'
    CfgEntryLine  = '  {0}  ->  {1}'
    CfgFixBearer  = 'La entrada {0} tiene el token sin "Bearer ": se corregirá (era la causa de errores 401 y bloqueos de IP)'
    S5            = '5. Instancias de Home Assistant'
    S5Name        = '5. Instancias'
    TokenHelp1    = 'Necesitarás un token de larga duración de cada Home Assistant:'
    TokenHelp2    = 'Perfil (abajo a la izquierda) -> Seguridad -> Tokens de acceso de larga duración -> Crear token'
    TokenHelp3    = 'Recomendado: créalo con un usuario dedicado SIN permisos de administrador.'
    TokenHelp4    = 'Y añade antes la integración "Model Context Protocol Server" en Ajustes -> Dispositivos y servicios.'
    AskAddFirst   = 'Vamos a configurar la primera instancia.'
    AskAddMore    = '¿Añadir o actualizar otra instancia de Home Assistant? (S/N)'
    AskName       = 'Nombre corto (letras, números y guiones; p. ej. casa, apartamento)'
    BadName       = 'Nombre no válido: usa minúsculas, números y guiones (máx. 30)'
    AskUrl        = 'URL de Home Assistant (p. ej. http://192.168.1.10:8123)'
    AskUrlKeep    = 'URL de Home Assistant (Enter = {0})'
    BadUrl        = 'URL no válida: {0}'
    AskToken      = 'Token de larga duración (no se muestra al escribir)'
    AskTokenKeep  = 'Token de larga duración (Enter = mantener el actual)'
    TokenBearer   = 'Se ha quitado el prefijo "Bearer " que pegaste: el script lo añade solo'
    BadToken      = 'Eso no parece un token de Home Assistant (debe empezar por eyJ y tener tres partes separadas por puntos)'
    TokenGiveUp   = 'Demasiados intentos: se omite {0}'
    Planned       = '{0}: {1}'
    ToRemove      = 'Se quitará: {0}'
    NotFoundRemove = 'No existe la instancia {0}; nada que quitar'
    NoInstances   = 'No hay instancias que configurar'
    S6            = '6. Comprobaciones contra Home Assistant'
    S6Name        = '6. Comprobaciones'
    ChecksSkipped = 'Omitidas por parámetro -SkipChecks'
    BanNote       = 'Una sola petición por paso y sin reintentos: cada token erróneo cuenta para el bloqueo de IP de Home Assistant.'
    ChkTitle      = '{0}  ({1})'
    ChkReachOk    = 'Accesible'
    ChkUnreach    = 'No responde: {0}'
    ChkUnreachHint = 'Comprueba la IP, el puerto y, si es por VPN, que la VPN esté conectada.'
    ChkBanned     = 'Home Assistant responde 403: TU IP ESTÁ BLOQUEADA (ip_bans)'
    ChkBannedHint = 'Quita la IP de este equipo de /config/ip_bans.yaml, reinicia Home Assistant y cierra Claude Desktop antes de repetir.'
    ChkApiOk      = 'Token válido para la API'
    ChkApi401     = 'Token rechazado (401): está mal copiado, revocado o es de otra instancia'
    ChkApiOther   = 'Respuesta inesperada de /api/: {0}'
    ChkMcpOk      = 'Servidor MCP responde ({0})'
    ChkMcp404     = 'El endpoint /api/mcp no existe (404): falta añadir la integración "Model Context Protocol Server"'
    ChkMcp401     = '/api/mcp rechaza el token (401) aunque la API lo acepta: esta versión de HA solo admite OAuth en MCP'
    ChkMcpOther   = 'Respuesta inesperada de /api/mcp: {0}'
    ChkTools      = '{0} herramientas expuestas'
    ChkToolsNone  = 'No se pudo obtener la lista de herramientas (no es grave)'
    AskSaveUnreach = '¿Guardar la entrada igualmente? Útil si ahora no tienes la VPN conectada. (S/N)'
    AskDropBad    = 'La entrada {0} ya existe con un token que no funciona: Claude reintentará y puede bloquear tu IP. ¿Quitarla de la configuración? (S/N)'
    WillNotSave   = 'No se guardará {0}'
    S7            = '7. Escritura de la configuración'
    S7Name        = '7. Escritura'
    ClaudeOpenWarn = 'Claude Desktop está abierto: puede reescribir el fichero al cerrarse y perder los cambios.'
    ClaudeOpenAsk = 'Ciérralo del todo (bandeja del sistema -> Salir) y pulsa Enter. Escribe C para continuar igualmente'
    ClaudeStill   = 'Claude Desktop sigue abierto; se continúa igualmente'
    CfgBackup     = 'Copia de seguridad: {0}'
    CfgCreated    = 'Fichero creado'
    EntryOk       = '{0} ya está correcta  [{1}]'
    EntryAdded    = '{0} añadida  [{1}]'
    EntryUpdated  = '{0} actualizada  [{1}]'
    EntryRemoved  = '{0} quitada  [{1}]'
    NothingWrite  = 'No hay cambios que escribir'
    VerifyFail    = 'Verificación tras escribir: la entrada {0} no quedó como se esperaba en {1}'
    Changes       = '{0} cambio(s)'
    S8            = '8. Prueba del puente (lo mismo que lanzará Claude Desktop)'
    S8Name        = '8. Puente'
    BridgeOk      = '{0}: el puente conecta y Home Assistant responde'
    BridgeFail    = '{0}: el puente no respondió. Últimas líneas: {1}'
    BridgeSkip    = '{0}: omitida (las comprobaciones previas no pasaron)'
    S9            = '9. Seguridad'
    S9Name        = '9. Seguridad'
    SecHttpPublic = '{0}: HTTP sin cifrar hacia una dirección que no es de red local ({1}). El token viaja en claro: usa HTTPS o una VPN.'
    SecSensitive  = '{0}: Claude puede accionar elementos sensibles: {1}'
    SecSensHint   = 'Si no quieres que Claude los toque, quítalos de Ajustes -> Asistentes de voz -> Exponer, en Home Assistant.'
    SecBroad      = '{0}: hay herramientas de alcance amplio: {1}'
    SecBroadHint  = 'Suelen indicar que el token es de un usuario administrador. Mejor un usuario dedicado sin permisos de administrador.'
    SecToken      = 'Los tokens se guardan en texto plano en claude_desktop_config.json: no subas ese fichero a repositorios ni a la nube.'
    SecBan        = 'Si tienes ip_ban_enabled, un token mal configurado puede dejarte fuera de tu propio Home Assistant.'
    SecOkS        = 'Sin advertencias'
    SecWarnS      = '{0} advertencia(s)'
    S10           = '10. Claude Desktop'
    S10Name       = '10. Claude Desktop'
    ClRunning     = 'Claude Desktop está en ejecución'
    ClRunningS    = 'En ejecución'
    ClNotRunning  = 'Claude Desktop no está en ejecución'
    ClNotRunningS = 'No iniciado'
    Summary       = 'Resumen'
    NothingDone   = 'Todo estaba ya instalado y configurado. No se ha cambiado nada.'
    Completed     = 'Instalación completada ({0} paso(s) aplicados).'
    NextTitle     = 'Siguientes pasos:'
    NsRestart     = 'Cierra Claude Desktop del todo (también desde la bandeja del sistema) y vuelve a abrirlo'
    NsOpen        = 'Abre Claude Desktop'
    NsUnban       = 'Desbloquea la IP de este equipo en {0} y vuelve a ejecutar el script'
    NsFixToken    = 'Crea un token nuevo para {0} y vuelve a ejecutar el script'
    NsAddInteg    = 'Añade la integración "Model Context Protocol Server" en {0} y vuelve a ejecutar el script'
    NsTry         = 'Después, pregunta a Claude: "¿qué luces hay encendidas en {0}?"'
    AllReady      = 'Todo listo: pregunta a Claude por el estado de tu casa para probarlo.'
    FinalNote     = 'Claude solo ve y controla las entidades que expones a Assist en cada Home Assistant. Revísalas.'
  }
  en = @{
    Subtitle      = 'Connects Claude Desktop to Home Assistant (local network MCP)'
    ForceMode     = '-Force mode: entries are rewritten and mcp-remote is reinstalled'
    Done          = 'Done'
    Skipped       = 'Skipped'
    Yes           = 'Y'
    No            = 'N'
    S1            = '1. Working directory: {0}'
    S1Name        = '1. Directory'
    Exists        = 'Already exists'
    Created       = 'Created'
    S2            = '2. Node.js'
    S2Name        = '2. Node.js'
    NodeFound     = 'Node.js {0} at {1}'
    NodeMissing   = 'Node.js is not installed. It is required for the mcp-remote bridge.'
    NodeAsk       = 'Install it now with winget (Node.js LTS)? (Y/N)'
    NodeNoWinget  = 'winget is not available. Install Node.js LTS from https://nodejs.org and run the script again.'
    NodeInstalling = 'Installing Node.js LTS with winget...'
    NodeFail      = 'Node.js still not found after installation. Close this console, open a new one and run the script again.'
    NodeStopped   = 'Installation stopped: cannot continue without Node.js.'
    NodeInstalled = 'Installed'
    NpmMissing    = 'npm.cmd not found next to node.exe ({0})'
    S3            = '3. mcp-remote (in {0})'
    S3Name        = '3. mcp-remote'
    McpUpToDate   = 'Already installed and up to date: {0}'
    McpNoCheck    = 'Installed: {0} (could not check the latest version)'
    McpInstalling = 'Installing mcp-remote {0}...'
    McpUpdating   = 'Updating mcp-remote {0} -> {1}...'
    McpFail       = 'npm install failed (exit code {0}): {1}'
    McpNoProxy    = 'Installation did not leave {0}. Has the package layout changed?'
    McpDone       = 'mcp-remote {0}'
    S4            = '4. Claude Desktop configuration'
    S4Name        = '4. Claude config'
    CfgFile       = 'File: {0}'
    CfgNone       = 'No claude_desktop_config.json found; it will be created at {0}'
    CfgMulti      = 'Found {0} Claude config files: updating all of them (the app reads only one)'
    CfgBadJson    = 'claude_desktop_config.json is not valid JSON. Fix it manually or restore a .bak copy: {0}'
    CfgExisting   = 'Home Assistant instances already configured:'
    CfgNoExisting = 'No Home Assistant instance configured yet'
    CfgEntryLine  = '  {0}  ->  {1}'
    CfgFixBearer  = 'Entry {0} has the token without "Bearer ": it will be fixed (it causes 401 errors and IP bans)'
    S5            = '5. Home Assistant instances'
    S5Name        = '5. Instances'
    TokenHelp1    = 'You will need a long-lived access token from each Home Assistant:'
    TokenHelp2    = 'Profile (bottom left) -> Security -> Long-lived access tokens -> Create token'
    TokenHelp3    = 'Recommended: create it with a dedicated user WITHOUT administrator rights.'
    TokenHelp4    = 'And first add the "Model Context Protocol Server" integration in Settings -> Devices & services.'
    AskAddFirst   = 'Let''s configure the first instance.'
    AskAddMore    = 'Add or update another Home Assistant instance? (Y/N)'
    AskName       = 'Short name (letters, digits and hyphens; e.g. home, cabin)'
    BadName       = 'Invalid name: use lowercase letters, digits and hyphens (max 30)'
    AskUrl        = 'Home Assistant URL (e.g. http://192.168.1.10:8123)'
    AskUrlKeep    = 'Home Assistant URL (Enter = {0})'
    BadUrl        = 'Invalid URL: {0}'
    AskToken      = 'Long-lived token (hidden while typing)'
    AskTokenKeep  = 'Long-lived token (Enter = keep the current one)'
    TokenBearer   = 'Removed the "Bearer " prefix you pasted: the script adds it itself'
    BadToken      = 'That does not look like a Home Assistant token (it must start with eyJ and have three dot-separated parts)'
    TokenGiveUp   = 'Too many attempts: skipping {0}'
    Planned       = '{0}: {1}'
    ToRemove      = 'Will be removed: {0}'
    NotFoundRemove = 'Instance {0} does not exist; nothing to remove'
    NoInstances   = 'No instances to configure'
    S6            = '6. Checks against Home Assistant'
    S6Name        = '6. Checks'
    ChecksSkipped = 'Skipped by -SkipChecks'
    BanNote       = 'One request per step and no retries: every wrong token counts towards Home Assistant''s IP ban.'
    ChkTitle      = '{0}  ({1})'
    ChkReachOk    = 'Reachable'
    ChkUnreach    = 'No response: {0}'
    ChkUnreachHint = 'Check the IP, the port and, if it goes through a VPN, that the VPN is connected.'
    ChkBanned     = 'Home Assistant answers 403: YOUR IP IS BANNED (ip_bans)'
    ChkBannedHint = 'Remove this computer''s IP from /config/ip_bans.yaml, restart Home Assistant and quit Claude Desktop before retrying.'
    ChkApiOk      = 'Token valid for the API'
    ChkApi401     = 'Token rejected (401): badly copied, revoked or from another instance'
    ChkApiOther   = 'Unexpected answer from /api/: {0}'
    ChkMcpOk      = 'MCP server responds ({0})'
    ChkMcp404     = 'Endpoint /api/mcp does not exist (404): add the "Model Context Protocol Server" integration'
    ChkMcp401     = '/api/mcp rejects the token (401) although the API accepts it: this HA version only allows OAuth for MCP'
    ChkMcpOther   = 'Unexpected answer from /api/mcp: {0}'
    ChkTools      = '{0} tools exposed'
    ChkToolsNone  = 'Could not get the tool list (not critical)'
    AskSaveUnreach = 'Save the entry anyway? Useful if your VPN is not connected right now. (Y/N)'
    AskDropBad    = 'Entry {0} already exists with a token that does not work: Claude will keep retrying and may ban your IP. Remove it from the configuration? (Y/N)'
    WillNotSave   = '{0} will not be saved'
    S7            = '7. Writing the configuration'
    S7Name        = '7. Writing'
    ClaudeOpenWarn = 'Claude Desktop is running: it may rewrite the file when it quits and lose the changes.'
    ClaudeOpenAsk = 'Quit it completely (system tray -> Quit) and press Enter. Type C to continue anyway'
    ClaudeStill   = 'Claude Desktop is still running; continuing anyway'
    CfgBackup     = 'Backup: {0}'
    CfgCreated    = 'File created'
    EntryOk       = '{0} is already correct  [{1}]'
    EntryAdded    = '{0} added  [{1}]'
    EntryUpdated  = '{0} updated  [{1}]'
    EntryRemoved  = '{0} removed  [{1}]'
    NothingWrite  = 'No changes to write'
    VerifyFail    = 'Post-write check: entry {0} is not as expected in {1}'
    Changes       = '{0} change(s)'
    S8            = '8. Bridge test (the same thing Claude Desktop will launch)'
    S8Name        = '8. Bridge'
    BridgeOk      = '{0}: the bridge connects and Home Assistant answers'
    BridgeFail    = '{0}: the bridge did not answer. Last lines: {1}'
    BridgeSkip    = '{0}: skipped (previous checks did not pass)'
    S9            = '9. Security'
    S9Name        = '9. Security'
    SecHttpPublic = '{0}: unencrypted HTTP to a non-local address ({1}). The token travels in clear text: use HTTPS or a VPN.'
    SecSensitive  = '{0}: Claude can operate sensitive items: {1}'
    SecSensHint   = 'If you do not want Claude to touch them, unexpose them in Settings -> Voice assistants -> Expose, in Home Assistant.'
    SecBroad      = '{0}: broad-scope tools available: {1}'
    SecBroadHint  = 'This usually means the token belongs to an administrator. Prefer a dedicated non-admin user.'
    SecToken      = 'Tokens are stored in plain text in claude_desktop_config.json: do not push that file to repositories or the cloud.'
    SecBan        = 'If ip_ban_enabled is on, a misconfigured token can lock you out of your own Home Assistant.'
    SecOkS        = 'No warnings'
    SecWarnS      = '{0} warning(s)'
    S10           = '10. Claude Desktop'
    S10Name       = '10. Claude Desktop'
    ClRunning     = 'Claude Desktop is running'
    ClRunningS    = 'Running'
    ClNotRunning  = 'Claude Desktop is not running'
    ClNotRunningS = 'Not running'
    Summary       = 'Summary'
    NothingDone   = 'Everything was already installed and configured. Nothing was changed.'
    Completed     = 'Installation completed ({0} step(s) applied).'
    NextTitle     = 'Next steps:'
    NsRestart     = 'Fully quit Claude Desktop (including from the system tray) and reopen it'
    NsOpen        = 'Open Claude Desktop'
    NsUnban       = 'Unban this computer''s IP in {0} and run the script again'
    NsFixToken    = 'Create a new token for {0} and run the script again'
    NsAddInteg    = 'Add the "Model Context Protocol Server" integration in {0} and run the script again'
    NsTry         = 'Then ask Claude: "which lights are on in {0}?"'
    AllReady      = 'All set: ask Claude about your home to try it out.'
    FinalNote     = 'Claude only sees and controls the entities you expose to Assist in each Home Assistant. Review them.'
  }
}

# ---------------------------------------------------------------------------
# Idioma / Language
# ---------------------------------------------------------------------------
if (-not $Lang) {
    $detected = if ((Get-UICulture).TwoLetterISOLanguageName -eq 'es') { 'es' } else { 'en' }
    do {
        $answer = (Read-Host "Idioma / Language [es/en] (Enter = $detected)").Trim().ToLower()
        if (-not $answer) { $answer = $detected }
    } until ($answer -in 'es', 'en')
    $Lang = $answer
}
$L = $Strings[$Lang]
function T([string]$Key) { $L[$Key] -f $args }

# ---------------------------------------------------------------------------
# Banner
# ---------------------------------------------------------------------------
$banner = @'
  ____ _                 _                _   _    _
 / ___| | __ _ _   _  __| | ___     _    | | | |  / \
| |   | |/ _` | | | |/ _` |/ _ \  _| |_  | |_| | / _ \
| |___| | (_| | |_| | (_| |  __/ |_   _| |  _  |/ ___ \
 \____|_|\__,_|\__,_|\__,_|\___|   |_|   |_| |_/_/   \_\
'@
Write-Host ''
Write-Host $banner -ForegroundColor DarkCyan
Write-Host ('{0,58}' -f "by mainmind.com  ·  v$ScriptVersion") -ForegroundColor Gray
Write-Host ('  ' + ('-' * 56)) -ForegroundColor DarkGray
Write-Host "  $(T Subtitle)" -ForegroundColor Gray
if ($Force) { Write-Host "  $(T ForceMode)" -ForegroundColor Yellow }

# ---------------------------------------------------------------------------
# Utilidades / Helpers
# ---------------------------------------------------------------------------
$Summary = [System.Collections.Generic.List[object]]::new()
function Add-Result([string]$Step, [bool]$IsDone, [string]$Detail) {
    $Summary.Add([pscustomobject]@{ Step = $Step; IsDone = $IsDone; Detail = $Detail })
}
function Write-Step($msg)  { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Ok($msg)    { Write-Host "    [OK]   $msg" -ForegroundColor Green }
function Write-Skip($msg)  { Write-Host "    [SKIP] $msg" -ForegroundColor DarkGray }
function Write-Warn2($msg) { Write-Host "    [!]    $msg" -ForegroundColor Yellow }
function Write-Fail($msg)  { Write-Host "    [X]    $msg" -ForegroundColor Red }
function Write-Info($msg)  { Write-Host "           $msg" -ForegroundColor Gray }

function Ask-YesNo([string]$Question) {
    $yes = T Yes; $no = T No
    do { $r = (Read-Host "           $Question").Trim().ToUpper() } until ($r -in $yes, $no)
    return ($r -eq $yes)
}

# UTF-8 sin BOM / without BOM (PS 5.1 -Encoding UTF8 adds a BOM)
function Write-Utf8NoBom([string]$Path, [string]$Content) {
    [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

function ConvertFrom-SecureToPlain([securestring]$Secure) {
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try     { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

# Token: sin "Bearer " y sin espacios / Token without "Bearer " and whitespace
function Get-RawToken([string]$Value) {
    if (-not $Value) { return '' }
    $v = $Value.Trim()
    if ($v -match '^(?i)bearer\s+(.+)$') { $v = $Matches[1].Trim() }
    return $v
}
function Test-TokenShape([string]$Token) { return ($Token -match '^eyJ[\w-]+\.[\w-]+\.[\w-]+$') }

# URL base normalizada: esquema://host:puerto (sin /api/mcp) / Normalized base URL
function ConvertTo-HaBase([string]$Value) {
    $u = $Value.Trim().TrimEnd('/')
    $u = $u -replace '(?i)/api/mcp$', ''
    if ($u -notmatch '^(?i)https?://') { $u = "http://$u" }
    $uri = $null
    if (-not [Uri]::TryCreate($u, [UriKind]::Absolute, [ref]$uri)) { return $null }
    if ($uri.AbsolutePath -ne '/' -and $uri.AbsolutePath -ne '') { return $null }
    $explicitPort = $u -match '^(?i)https?://(\[[^\]]+\]|[^/:]+):\d+'
    $port = if ($explicitPort) { $uri.Port } elseif ($uri.Scheme -eq 'http') { 8123 } else { 443 }
    return '{0}://{1}:{2}' -f $uri.Scheme, $uri.Host, $port
}

# ¿Dirección de red local? / Local network address? (RFC1918, loopback, link-local, CGNAT/Tailscale, ULA)
function Test-PrivateHost([string]$HostName) {
    $h = $HostName.Trim('[', ']')
    $ip = $null
    if ([System.Net.IPAddress]::TryParse($h, [ref]$ip)) {
        if ([System.Net.IPAddress]::IsLoopback($ip)) { return $true }
        $b = $ip.GetAddressBytes()
        if ($ip.AddressFamily -eq 'InterNetwork') {
            return ($b[0] -eq 10) -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or
                   ($b[0] -eq 192 -and $b[1] -eq 168) -or ($b[0] -eq 169 -and $b[1] -eq 254) -or
                   ($b[0] -eq 100 -and $b[1] -ge 64 -and $b[1] -le 127)
        }
        return (($b[0] -band 0xFE) -eq 0xFC) -or ($b[0] -eq 0xFE -and ($b[1] -band 0xC0) -eq 0x80)
    }
    return ($h -notmatch '\.') -or ($h -match '(?i)\.(local|lan|home|internal|home\.arpa)$')
}
function Test-IsLocalhost([string]$HostName) {
    $h = $HostName.Trim('[', ']')
    if ($h -eq 'localhost') { return $true }
    $ip = $null
    return ([System.Net.IPAddress]::TryParse($h, [ref]$ip) -and [System.Net.IPAddress]::IsLoopback($ip))
}

# Petición HTTP sin excepciones, compatible con PS 5.1 y 7 / Exception-free HTTP request (PS 5.1 and 7)
function Invoke-Ha([string]$Method, [string]$Uri, [hashtable]$Headers, [string]$Body) {
    $p = @{ Method = $Method; Uri = $Uri; UseBasicParsing = $true; TimeoutSec = 10; ErrorAction = 'Stop' }
    if ($Headers) { $p.Headers = $Headers }
    if ($Body)    { $p.Body = [Text.Encoding]::UTF8.GetBytes($Body); $p.ContentType = 'application/json' }
    try {
        $r = Invoke-WebRequest @p
        $sid = $null
        if ($r.Headers -and $r.Headers['Mcp-Session-Id']) { $sid = @($r.Headers['Mcp-Session-Id'])[0] }
        return [pscustomobject]@{ Status = [int]$r.StatusCode; Content = [string]$r.Content; SessionId = $sid; Error = $null }
    } catch {
        $st = 0
        if ($_.Exception.Response) { try { $st = [int]$_.Exception.Response.StatusCode } catch { } }
        return [pscustomobject]@{ Status = $st; Content = "$($_.ErrorDetails.Message)"; SessionId = $null; Error = $_.Exception.Message }
    }
}

# Respuesta JSON-RPC en JSON directo o en SSE (data: ...) / JSON-RPC answer as plain JSON or SSE
function ConvertFrom-JsonRpc([string]$Content) {
    if (-not $Content) { return $null }
    try { return ($Content | ConvertFrom-Json) } catch { }
    $data = @($Content -split "`r?`n" | Where-Object { $_ -match '^data:' } | ForEach-Object { $_.Substring(5).Trim() })
    for ($i = $data.Count - 1; $i -ge 0; $i--) {
        try { return ($data[$i] | ConvertFrom-Json) } catch { }
    }
    return $null
}

function Get-ClaudeDesktopProcess {
    # claude.exe también puede ser Claude Code (CLI): se filtra por ruta / claude.exe may also be Claude Code
    Get-Process -Name 'claude' -ErrorAction SilentlyContinue |
        Where-Object {
            ($_.Path -and $_.Path -match 'AnthropicClaude|\\WindowsApps\\Claude_|\\Programs\\Claude\\') -or
            (-not $_.Path -and $_.MainWindowHandle -ne 0)
        } | Select-Object -First 1
}

# ---------------------------------------------------------------------------
# 1. Directorio de trabajo / Working directory
# ---------------------------------------------------------------------------
Write-Step (T S1 $WorkDir)
if (Test-Path $WorkDir) {
    Write-Skip (T Exists)
    Add-Result (T S1Name) $false (T Exists)
} else {
    New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null
    Write-Ok (T Created)
    Add-Result (T S1Name) $true (T Created)
}

# ---------------------------------------------------------------------------
# 2. Node.js
# ---------------------------------------------------------------------------
Write-Step (T S2)
function Find-NodeExe {
    $cmd = Get-Command node.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    foreach ($c in "$env:ProgramFiles\nodejs\node.exe", "${env:ProgramFiles(x86)}\nodejs\node.exe", "$env:LOCALAPPDATA\Programs\nodejs\node.exe") {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return $null
}
$NodeExe = Find-NodeExe
$nodeInstalled = $false
if (-not $NodeExe) {
    Write-Warn2 (T NodeMissing)
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { Write-Fail (T NodeNoWinget); exit 1 }
    if (-not (Ask-YesNo (T NodeAsk))) { Write-Host "`n$(T NodeStopped)" -ForegroundColor Yellow; exit 1 }
    Write-Info (T NodeInstalling)
    winget install --id OpenJS.NodeJS.LTS -e --accept-source-agreements --accept-package-agreements --silent
    # Refrescar PATH de esta sesión / Refresh this session's PATH
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
    $NodeExe = Find-NodeExe
    if (-not $NodeExe) { Write-Fail (T NodeFail); exit 1 }
    $nodeInstalled = $true
}
$NodeVer = (& $NodeExe --version).Trim()
$NpmCmd  = Join-Path (Split-Path $NodeExe) 'npm.cmd'
if (-not (Test-Path $NpmCmd)) { throw (T NpmMissing $NpmCmd) }
if ($nodeInstalled) {
    Write-Ok (T NodeFound $NodeVer $NodeExe)
    Add-Result (T S2Name) $true "$(T NodeInstalled) $NodeVer"
} else {
    Write-Skip (T NodeFound $NodeVer $NodeExe)
    Add-Result (T S2Name) $false $NodeVer
}

# ---------------------------------------------------------------------------
# 3. mcp-remote local (WorkDir\node, sin npx ni instalación global / no npx, no global install)
#    Claude Desktop lanza node.exe con ruta absoluta: sin depender del PATH ni de descargas al arrancar.
#    Claude Desktop launches node.exe by absolute path: no PATH dependency, no download at startup.
# ---------------------------------------------------------------------------
Write-Step (T S3 $NodeDir)
function Get-InstalledMcpRemote {
    $pj = Join-Path $NodeDir 'node_modules\mcp-remote\package.json'
    if (-not (Test-Path $pj)) { return $null }
    try { return (Get-Content $pj -Raw | ConvertFrom-Json).version } catch { return $null }
}
$prevEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'   # npm escribe avisos en stderr / npm writes notices to stderr
$latest = (& $NpmCmd view mcp-remote version 2>$null | Out-String).Trim()
$ErrorActionPreference = $prevEap
if ($LASTEXITCODE -ne 0) { $latest = '' }
$installed = Get-InstalledMcpRemote

if ($installed -and (Test-Path $ProxyJs) -and -not $Force -and (-not $latest -or $installed -eq $latest)) {
    if ($latest) { Write-Skip (T McpUpToDate $installed) } else { Write-Skip (T McpNoCheck $installed) }
    Add-Result (T S3Name) $false $installed
} else {
    $target = if ($latest) { $latest } else { 'latest' }
    if ($installed) { Write-Info (T McpUpdating $installed $target) } else { Write-Info (T McpInstalling $target) }
    New-Item -ItemType Directory -Path $NodeDir -Force | Out-Null
    $ErrorActionPreference = 'Continue'
    $npmOut = & $NpmCmd install "mcp-remote@$target" --prefix $NodeDir --no-fund --no-audit --loglevel=error 2>&1 | Out-String
    $npmCode = $LASTEXITCODE
    $ErrorActionPreference = $prevEap
    if ($npmCode -ne 0) { throw (T McpFail $npmCode (($npmOut.Trim() -split "`r?`n" | Select-Object -Last 3) -join ' | ')) }
    if (-not (Test-Path $ProxyJs)) { throw (T McpNoProxy $ProxyJs) }
    $installed = Get-InstalledMcpRemote
    Write-Ok (T McpDone $installed)
    Add-Result (T S3Name) $true $installed
}

# ---------------------------------------------------------------------------
# 4. Configuración de Claude Desktop: localizar y leer / locate and read
# ---------------------------------------------------------------------------
Write-Step (T S4)
# La ubicación cambia según la versión de Claude Desktop y la app solo lee UNA: se actualizan todas.
# The location differs across Claude Desktop builds and the app reads only ONE: update every one found.
function Find-ClaudeConfigs {
    $list = @()
    $list += Join-Path $env:APPDATA 'Claude\claude_desktop_config.json'
    $list += @(Get-ChildItem "$env:LOCALAPPDATA\Packages" -Directory -Filter 'Claude_*' -ErrorAction SilentlyContinue |
               ForEach-Object { Join-Path $_.FullName 'LocalCache\Roaming\Claude\claude_desktop_config.json' })
    $dataRoot = Join-Path $env:LOCALAPPDATA 'Claude-Data'
    if (Test-Path $dataRoot) {
        $list += @(Get-ChildItem $dataRoot -Recurse -Depth 3 -File -Filter 'claude_desktop_config.json' -ErrorAction SilentlyContinue |
                   ForEach-Object { $_.FullName })
    }
    $list | Select-Object -Unique
}
function Get-NewConfigPath {
    $dataDirs = @(Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Claude-Data') -Directory -ErrorAction SilentlyContinue)
    if ($dataDirs) { return Join-Path $dataDirs[0].FullName 'claude_desktop_config.json' }
    $pkg = @(Get-ChildItem "$env:LOCALAPPDATA\Packages" -Directory -Filter 'Claude_*' -ErrorAction SilentlyContinue)
    if ($pkg) { return Join-Path $pkg[0].FullName 'LocalCache\Roaming\Claude\claude_desktop_config.json' }
    return Join-Path $env:APPDATA 'Claude\claude_desktop_config.json'
}
function Read-ClaudeConfig([string]$Path) {
    $c = [pscustomobject]@{}
    if (Test-Path $Path) {
        $raw = Get-Content $Path -Raw -Encoding UTF8
        if ($raw -and $raw.Trim()) {
            try { $c = $raw | ConvertFrom-Json } catch { throw (T CfgBadJson $Path) }
        }
    }
    return $c
}
# Entradas de Home Assistant: cualquier servidor cuyos argumentos apunten a /api/mcp
# Home Assistant entries: any server whose args point to /api/mcp
function Get-HaEntries($Cfg) {
    $found = [ordered]@{}
    if (-not ($Cfg.PSObject.Properties.Name -contains 'mcpServers')) { return $found }
    foreach ($p in $Cfg.mcpServers.PSObject.Properties) {
        $argsList = @($p.Value.args)
        $urlArg = $argsList | Where-Object { "$_" -match '(?i)^https?://.+/api/mcp/?$' } | Select-Object -First 1
        if (-not $urlArg) { continue }
        $token = ''
        if ($p.Value.PSObject.Properties.Name -contains 'env') {
            $envVals = @($p.Value.env.PSObject.Properties | ForEach-Object { "$($_.Value)" })
            $token = $envVals | Where-Object { (Get-RawToken $_) -match '^eyJ' } | Select-Object -First 1
        }
        if (-not $token) {
            # Token incrustado en la cabecera / token inlined in the header argument
            $hdr = $argsList | Where-Object { "$_" -match '(?i)^Authorization:\s*(Bearer\s+)?eyJ' } | Select-Object -First 1
            if ($hdr) { $token = ($hdr -replace '(?i)^Authorization:\s*', '') }
        }
        $found[$p.Name] = [pscustomobject]@{
            Key       = $p.Name
            Base      = ConvertTo-HaBase $urlArg
            RawEntry  = $p.Value
            Token     = Get-RawToken $token
            NoBearer  = ($token -and $token.Trim() -notmatch '^(?i)bearer\s')
        }
    }
    return $found
}

if ($ClaudeConfigPath) {
    $targets = @($ClaudeConfigPath)
} else {
    $targets = @(Find-ClaudeConfigs | Where-Object { Test-Path $_ })
    if ($targets.Count -eq 0) {
        $targets = @(Get-NewConfigPath)
        Write-Warn2 (T CfgNone $targets[0])
    } elseif ($targets.Count -gt 1) {
        Write-Warn2 (T CfgMulti $targets.Count)
    }
}
foreach ($t in $targets) { Write-Ok (T CfgFile $t) }

# Entradas actuales: unión de todos los ficheros (la primera aparición gana)
# Current entries: union of all files (first occurrence wins)
$Existing = [ordered]@{}
foreach ($t in $targets) {
    $e = Get-HaEntries (Read-ClaudeConfig $t)
    foreach ($k in $e.Keys) { if (-not $Existing.Contains($k)) { $Existing[$k] = $e[$k] } }
}
if ($Existing.Count -gt 0) {
    Write-Info (T CfgExisting)
    foreach ($k in $Existing.Keys) {
        Write-Info (T CfgEntryLine $k $Existing[$k].Base)
        if ($Existing[$k].NoBearer) { Write-Warn2 (T CfgFixBearer $k) }
    }
} else {
    Write-Skip (T CfgNoExisting)
}
Add-Result (T S4Name) $false ("{0} / {1}" -f $targets.Count, $Existing.Count)

# ---------------------------------------------------------------------------
# 5. Instancias / Instances
# ---------------------------------------------------------------------------
Write-Step (T S5)
$Instances = [ordered]@{}
foreach ($k in $Existing.Keys) {
    $Instances[$k] = [pscustomobject]@{ Key = $k; Base = $Existing[$k].Base; Token = $Existing[$k].Token
                                        IsNew = $false; Remove = $false; Write = $true; Status = 'pending' }
}

function ConvertTo-EntryKey([string]$ShortName) {
    $n = $ShortName.Trim().ToLower()
    if ($n -notmatch '^ha-') { $n = "ha-$n" }
    return $n
}
function Read-Instance([string]$PresetName, [string]$PresetUrl) {
    # Nombre / Name
    $key = $null
    if ($PresetName) { $key = ConvertTo-EntryKey $PresetName }
    while (-not $key) {
        $n = (Read-Host "           $(T AskName)").Trim().ToLower()
        if ($n -match '^(ha-)?[a-z0-9][a-z0-9-]{0,29}$') { $key = ConvertTo-EntryKey $n } else { Write-Warn2 (T BadName) }
    }
    $prev = if ($Instances.Contains($key)) { $Instances[$key] } else { $null }
    # URL
    $base = $null
    if ($PresetUrl) {
        $base = ConvertTo-HaBase $PresetUrl
        if (-not $base) { throw (T BadUrl $PresetUrl) }
    }
    while (-not $base) {
        $q = if ($prev) { T AskUrlKeep $prev.Base } else { T AskUrl }
        $u = (Read-Host "           $q").Trim()
        if (-not $u -and $prev) { $base = $prev.Base; break }
        $base = ConvertTo-HaBase $u
        if (-not $base) { Write-Warn2 (T BadUrl $u) }
    }
    # Token (oculto / hidden)
    $token = $null
    for ($i = 0; $i -lt 3 -and -not $token; $i++) {
        $q = if ($prev -and $prev.Token) { T AskTokenKeep } else { T AskToken }
        $plain = ConvertFrom-SecureToPlain (Read-Host "           $q" -AsSecureString)
        if (-not $plain -and $prev -and $prev.Token) { $token = $prev.Token; break }
        if ($plain.Trim() -match '^(?i)bearer\s') { Write-Info (T TokenBearer) }
        $raw = Get-RawToken $plain
        if (Test-TokenShape $raw) { $token = $raw } else { Write-Warn2 (T BadToken) }
    }
    if (-not $token) { Write-Warn2 (T TokenGiveUp $key); return }
    $Instances[$key] = [pscustomobject]@{ Key = $key; Base = $base; Token = $token
                                          IsNew = -not $Existing.Contains($key); Remove = $false; Write = $true; Status = 'pending' }
}

foreach ($r in @($Remove)) {
    if (-not $r) { continue }
    $k = ConvertTo-EntryKey $r
    if ($Instances.Contains($k)) { $Instances[$k].Remove = $true; Write-Warn2 (T ToRemove $k) }
    else { Write-Skip (T NotFoundRemove $k) }
}

if ($Name -or $Url) {
    if (-not $Name) { $Name = ([Uri](ConvertTo-HaBase $Url)).Host -replace '[^a-z0-9-]', '-' }
    if (-not $Url -and -not $Instances.Contains((ConvertTo-EntryKey $Name))) { throw (T BadUrl '') }
    Write-Info (T TokenHelp1); Write-Info "  $(T TokenHelp2)"
    Read-Instance $Name $Url
} elseif (-not $Remove) {
    Write-Info (T TokenHelp1)
    Write-Info "  $(T TokenHelp2)"
    Write-Info "  $(T TokenHelp3)"
    Write-Info "  $(T TokenHelp4)"
    if ($Instances.Count -eq 0) {
        Write-Info (T AskAddFirst)
        Read-Instance $null $null
    }
    while (Ask-YesNo (T AskAddMore)) { Read-Instance $null $null }
}

$active = @($Instances.Values | Where-Object { -not $_.Remove })
if ($Instances.Count -eq 0) { Write-Warn2 (T NoInstances) }
foreach ($i in $active) { Write-Ok (T Planned $i.Key $i.Base) }
Add-Result (T S5Name) $false ("{0}" -f (@($Instances.Values | ForEach-Object Key) -join ', '))

# ---------------------------------------------------------------------------
# 6. Comprobaciones / Checks  (una petición por paso, sin reintentos / one request per step, no retries)
# ---------------------------------------------------------------------------
Write-Step (T S6)
$SensitiveRx = '(?i)alarm|garaj|garage|puerta|door|portal|port[oó]n|gate|cerradura|lock|nos_vamos|away'
$BroadRx     = '(?i)call_action|config__|hassio__|reload_config|system_log'
$initBody = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"Install-ClaudeHA","version":"' + $ScriptVersion + '"}}}'

if ($SkipChecks) {
    Write-Skip (T ChecksSkipped)
    foreach ($i in $active) { $i.Status = 'unchecked' }
    Add-Result (T S6Name) $false (T ChecksSkipped)
} elseif ($active.Count -gt 0) {
    Write-Info (T BanNote)
    foreach ($i in $active) {
        Write-Host ("`n    " + (T ChkTitle $i.Key $i.Base)) -ForegroundColor White
        $i | Add-Member -NotePropertyName Tools -NotePropertyValue @() -Force

        # a) Alcance sin autenticar (no cuenta como intento fallido) / unauthenticated reachability (not a failed login)
        $r = Invoke-Ha 'GET' "$($i.Base)/manifest.json" $null $null
        if ($r.Status -eq 0) {
            Write-Warn2 (T ChkUnreach $r.Error); Write-Info (T ChkUnreachHint)
            $i.Status = 'unreachable'
            $i.Write = Ask-YesNo (T AskSaveUnreach)
            continue
        }
        if ($r.Status -eq 403) {
            Write-Fail (T ChkBanned); Write-Info (T ChkBannedHint)
            $i.Status = 'banned'; $i.Write = $false
            continue
        }
        Write-Ok (T ChkReachOk)

        # b) Token contra la API / Token against the API
        $auth = @{ Authorization = "Bearer $($i.Token)" }
        $r = Invoke-Ha 'GET' "$($i.Base)/api/" $auth $null
        if ($r.Status -eq 403) { Write-Fail (T ChkBanned); Write-Info (T ChkBannedHint); $i.Status = 'banned'; $i.Write = $false; continue }
        if ($r.Status -eq 401) {
            Write-Fail (T ChkApi401); $i.Status = 'badtoken'; $i.Write = $false
            if (-not $i.IsNew) { $i.Remove = Ask-YesNo (T AskDropBad $i.Key) }
            continue
        }
        if ($r.Status -ne 200) { Write-Warn2 (T ChkApiOther $r.Status); $i.Status = 'error'; $i.Write = $false; continue }
        Write-Ok (T ChkApiOk)

        # c) Endpoint MCP / MCP endpoint
        $mh = @{ Authorization = "Bearer $($i.Token)"; Accept = 'application/json, text/event-stream' }
        $r = Invoke-Ha 'POST' "$($i.Base)/api/mcp" $mh $initBody
        if ($r.Status -eq 404) { Write-Fail (T ChkMcp404); $i.Status = 'nointegration'; $i.Write = $false; continue }
        if ($r.Status -eq 401) { Write-Fail (T ChkMcp401); $i.Status = 'oauthonly';     $i.Write = $false; continue }
        if ($r.Status -eq 403) { Write-Fail (T ChkBanned); Write-Info (T ChkBannedHint); $i.Status = 'banned'; $i.Write = $false; continue }
        $init = ConvertFrom-JsonRpc $r.Content
        if ($r.Status -ne 200 -or -not $init -or -not $init.result) { Write-Warn2 (T ChkMcpOther $r.Status); $i.Status = 'error'; $i.Write = $false; continue }
        $proto = "$($init.result.protocolVersion)"
        Write-Ok (T ChkMcpOk $proto)
        $i.Status = 'ok'

        # d) Herramientas expuestas (informativo) / Exposed tools (informational)
        if ($r.SessionId) { $mh['Mcp-Session-Id'] = $r.SessionId }
        $mh['MCP-Protocol-Version'] = $proto
        $null = Invoke-Ha 'POST' "$($i.Base)/api/mcp" $mh '{"jsonrpc":"2.0","method":"notifications/initialized"}'
        $r = Invoke-Ha 'POST' "$($i.Base)/api/mcp" $mh '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
        $tl = ConvertFrom-JsonRpc $r.Content
        if ($tl -and $tl.result -and $tl.result.tools) {
            $i.Tools = @($tl.result.tools | ForEach-Object { "$($_.name)" })
            Write-Ok (T ChkTools $i.Tools.Count)
        } else {
            Write-Skip (T ChkToolsNone)
        }
    }
    foreach ($i in @($active | Where-Object { -not $_.Write -and -not $_.Remove })) { Write-Warn2 (T WillNotSave $i.Key) }
    $okCount = @($active | Where-Object Status -eq 'ok').Count
    Add-Result (T S6Name) $false ("{0}/{1} OK" -f $okCount, $active.Count)
}

# ---------------------------------------------------------------------------
# 7. Escritura de la configuración / Writing the configuration
# ---------------------------------------------------------------------------
Write-Step (T S7)
function New-HaEntry($Inst) {
    $uri = [Uri]$Inst.Base
    $a = @($ProxyJs, "$($Inst.Base)/api/mcp")
    # mcp-remote rechaza HTTP salvo en localhost / mcp-remote refuses plain HTTP except on localhost
    if ($uri.Scheme -eq 'http' -and -not (Test-IsLocalhost $uri.Host)) { $a += '--allow-http' }
    $a += @('--header', $HeaderArg)
    $envObj = [pscustomobject]@{}
    $envObj | Add-Member -NotePropertyName $AuthEnv -NotePropertyValue ("Bearer " + $Inst.Token)
    return [pscustomobject][ordered]@{ command = $NodeExe; args = $a; env = $envObj }
}
function Test-EntryEqual($A, $B) {
    if (-not $A -or -not $B) { return $false }
    if ("$($A.command)" -ne "$($B.command)") { return $false }
    if ((@($A.args) -join "`n") -ne (@($B.args) -join "`n")) { return $false }
    if (-not ($A.PSObject.Properties.Name -contains 'env')) { return $false }
    return ("$($A.env.$AuthEnv)" -eq "$($B.env.$AuthEnv)")
}

$toWrite  = @($Instances.Values | Where-Object { $_.Write -and -not $_.Remove })
$toRemove = @($Instances.Values | Where-Object { $_.Remove -and $Existing.Contains($_.Key) })

# Calcular cambios antes de pedir que se cierre Claude / Work out changes before asking to quit Claude
$plan = @()
foreach ($cfgPath in $targets) {
    $cfg = Read-ClaudeConfig $cfgPath
    $servers = if ($cfg.PSObject.Properties.Name -contains 'mcpServers') { $cfg.mcpServers } else { $null }
    foreach ($i in $toWrite) {
        $cur = if ($servers -and ($servers.PSObject.Properties.Name -contains $i.Key)) { $servers.($i.Key) } else { $null }
        if ($Force -or -not (Test-EntryEqual $cur (New-HaEntry $i))) { $plan += [pscustomobject]@{ Path = $cfgPath; Key = $i.Key; Kind = $(if ($cur) { 'update' } else { 'add' }); Inst = $i } }
        else { Write-Skip (T EntryOk $i.Key $cfgPath) }
    }
    foreach ($i in $toRemove) {
        if ($servers -and ($servers.PSObject.Properties.Name -contains $i.Key)) { $plan += [pscustomobject]@{ Path = $cfgPath; Key = $i.Key; Kind = 'remove'; Inst = $i } }
    }
}

$cfgChanged = $false
if ($plan.Count -eq 0) {
    Write-Skip (T NothingWrite)
    Add-Result (T S7Name) $false (T NothingWrite)
} else {
    if (Get-ClaudeDesktopProcess) {
        Write-Warn2 (T ClaudeOpenWarn)
        while (Get-ClaudeDesktopProcess) {
            $resp = (Read-Host "           $(T ClaudeOpenAsk)").Trim().ToUpper()
            if ($resp -eq 'C') { Write-Warn2 (T ClaudeStill); break }
        }
    }
    foreach ($cfgPath in @($plan | ForEach-Object Path | Select-Object -Unique)) {
        $isNew = -not (Test-Path $cfgPath)
        $cfg = Read-ClaudeConfig $cfgPath
        if ($isNew) {
            New-Item -ItemType Directory -Path (Split-Path $cfgPath) -Force | Out-Null
            Write-Ok (T CfgCreated)
        } else {
            $backup = "$cfgPath.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
            Copy-Item $cfgPath $backup
            Write-Ok (T CfgBackup $backup)
        }
        if (-not ($cfg.PSObject.Properties.Name -contains 'mcpServers')) {
            $cfg | Add-Member -NotePropertyName mcpServers -NotePropertyValue ([pscustomobject]@{})
        }
        foreach ($p in @($plan | Where-Object Path -eq $cfgPath)) {
            switch ($p.Kind) {
                'remove' { $cfg.mcpServers.PSObject.Properties.Remove($p.Key); Write-Ok (T EntryRemoved $p.Key $cfgPath) }
                'update' { $cfg.mcpServers.($p.Key) = (New-HaEntry $p.Inst); Write-Ok (T EntryUpdated $p.Key $cfgPath) }
                'add'    { $cfg.mcpServers | Add-Member -NotePropertyName $p.Key -NotePropertyValue (New-HaEntry $p.Inst); Write-Ok (T EntryAdded $p.Key $cfgPath) }
            }
        }
        Write-Utf8NoBom $cfgPath ($cfg | ConvertTo-Json -Depth 20)

        # Verificación: JSON válido y entradas tal como se esperan / Verify valid JSON and expected entries
        $check = Read-ClaudeConfig $cfgPath
        foreach ($p in @($plan | Where-Object { $_.Path -eq $cfgPath -and $_.Kind -ne 'remove' })) {
            if (-not (Test-EntryEqual $check.mcpServers.($p.Key) (New-HaEntry $p.Inst))) { Write-Fail (T VerifyFail $p.Key $cfgPath) }
        }
    }
    $cfgChanged = $true
    Add-Result (T S7Name) $true (T Changes $plan.Count)
}

# ---------------------------------------------------------------------------
# 8. Prueba del puente / Bridge test
#    Lanza node + mcp-remote exactamente como Claude Desktop y envía "initialize" por stdio.
#    Solo si el token ya se validó: con un 401, mcp-remote intentaría OAuth y abriría el navegador.
#    Launches node + mcp-remote exactly as Claude Desktop and sends "initialize" over stdio.
#    Only after the token was validated: on a 401, mcp-remote would try OAuth and open the browser.
# ---------------------------------------------------------------------------
Write-Step (T S8)
function Test-Bridge($Inst) {
    $entry = New-HaEntry $Inst
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $entry.command
    $psi.Arguments = (@($entry.args) | ForEach-Object { '"' + ($_ -replace '"', '\"') + '"' }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $psi.EnvironmentVariables[$AuthEnv] = $entry.env.$AuthEnv
    $proc = [System.Diagnostics.Process]::Start($psi)
    try {
        $errTask = $proc.StandardError.ReadToEndAsync()
        $proc.StandardInput.WriteLine($initBody)
        $proc.StandardInput.Flush()
        $ok = $false
        $deadline = (Get-Date).AddSeconds(30)
        while ((Get-Date) -lt $deadline -and -not $proc.HasExited) {
            $lineTask = $proc.StandardOutput.ReadLineAsync()
            $remaining = [int][Math]::Max(1000, ($deadline - (Get-Date)).TotalMilliseconds)
            if (-not $lineTask.Wait($remaining)) { break }
            $line = $lineTask.Result
            if ($null -eq $line) { break }
            $msg = ConvertFrom-JsonRpc $line
            if ($msg -and $msg.id -eq 1) { $ok = [bool]$msg.result; break }
        }
    } finally {
        if (-not $proc.HasExited) { try { $proc.Kill() } catch { } }
    }
    $err = ''
    if ($errTask.Wait(3000)) { $err = $errTask.Result }
    # Nunca mostrar el token / never show the token
    $err = $err -replace [regex]::Escape($Inst.Token), '***'
    $tail = (($err.Trim() -split "`r?`n") | Where-Object { $_ } | Select-Object -Last 3) -join ' | '
    return [pscustomobject]@{ Ok = $ok; Tail = $tail }
}

$bridgeOk = 0; $bridgeFail = @()
foreach ($i in @($Instances.Values | Where-Object { $_.Write -and -not $_.Remove })) {
    if ($i.Status -ne 'ok') { Write-Skip (T BridgeSkip $i.Key); continue }
    $b = Test-Bridge $i
    if ($b.Ok) { Write-Ok (T BridgeOk $i.Key); $bridgeOk++ }
    else       { Write-Fail (T BridgeFail $i.Key $b.Tail); $bridgeFail += $i.Key }
}
Add-Result (T S8Name) $false ("{0} OK{1}" -f $bridgeOk, $(if ($bridgeFail) { ", KO: " + ($bridgeFail -join ', ') } else { '' }))

# ---------------------------------------------------------------------------
# 9. Seguridad / Security  (solo avisa, no cambia nada / warns only, changes nothing)
# ---------------------------------------------------------------------------
Write-Step (T S9)
$warnings = 0
foreach ($i in @($Instances.Values | Where-Object { -not $_.Remove })) {
    $uri = [Uri]$i.Base
    if ($uri.Scheme -eq 'http' -and -not (Test-PrivateHost $uri.Host)) { Write-Warn2 (T SecHttpPublic $i.Key $uri.Host); $warnings++ }
    $tools = @()
    if ($i.PSObject.Properties.Name -contains 'Tools') { $tools = @($i.Tools) }
    $sens = @($tools | Where-Object { $_ -match $SensitiveRx })
    if ($sens.Count -gt 0) { Write-Warn2 (T SecSensitive $i.Key ($sens -join ', ')); Write-Info (T SecSensHint); $warnings++ }
    $broad = @($tools | Where-Object { $_ -match $BroadRx })
    if ($broad.Count -gt 0) { Write-Warn2 (T SecBroad $i.Key ($broad -join ', ')); Write-Info (T SecBroadHint); $warnings++ }
}
Write-Info (T SecToken)
Write-Info (T SecBan)
Add-Result (T S9Name) $false $(if ($warnings) { T SecWarnS $warnings } else { T SecOkS })

# ---------------------------------------------------------------------------
# 10. Claude Desktop
# ---------------------------------------------------------------------------
Write-Step (T S10)
$clProc = Get-ClaudeDesktopProcess
if ($clProc) { Write-Ok (T ClRunning); Add-Result (T S10Name) $false (T ClRunningS) }
else         { Write-Skip (T ClNotRunning); Add-Result (T S10Name) $false (T ClNotRunningS) }

# ---------------------------------------------------------------------------
# Resumen / Summary
# ---------------------------------------------------------------------------
Write-Host "`n  $(T Summary)" -ForegroundColor Cyan
Write-Host ('  ' + ('-' * 56)) -ForegroundColor DarkGray
foreach ($r in $Summary) {
    $status = if ($r.IsDone) { T Done } else { T Skipped }
    $color  = if ($r.IsDone) { 'Green' } else { 'DarkGray' }
    Write-Host ('  {0,-22} {1,-8} {2}' -f $r.Step, $status, $r.Detail) -ForegroundColor $color
}
$changedSteps = @($Summary | Where-Object IsDone).Count
if ($changedSteps -eq 0) { Write-Host "`n  $(T NothingDone)" -ForegroundColor Green }
else                     { Write-Host "`n  $(T Completed $changedSteps)" -ForegroundColor Green }

# Siguientes pasos según el estado real / Next steps based on actual state
$next = @()
foreach ($i in @($Instances.Values | Where-Object { -not $_.Remove })) {
    switch ($i.Status) {
        'banned'        { $next += T NsUnban $i.Key }
        'badtoken'      { $next += T NsFixToken $i.Key }
        'nointegration' { $next += T NsAddInteg $i.Key }
    }
}
if ($cfgChanged)     { $next += if ($clProc) { T NsRestart } else { T NsOpen } }
elseif (-not $clProc) { $next += T NsOpen }

$firstOk = @($Instances.Values | Where-Object { $_.Status -eq 'ok' -and -not $_.Remove } | Select-Object -First 1)
if ($next.Count -eq 0) {
    Write-Host "`n  $(T AllReady)" -ForegroundColor Green
} else {
    Write-Host "`n  $(T NextTitle)" -ForegroundColor Cyan
    for ($n = 0; $n -lt $next.Count; $n++) { Write-Host ("    {0}. {1}" -f ($n + 1), $next[$n]) }
    if ($firstOk) { Write-Host ("    {0}. {1}" -f ($next.Count + 1), (T NsTry $firstOk[0].Key)) }
}
Write-Host "`n  $(T FinalNote)" -ForegroundColor Yellow
Write-Host ''
