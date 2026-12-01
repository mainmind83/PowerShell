# Claude + HA

**Install-ClaudeHA.ps1 · v1.0.0 · by [mainmind.com](https://mainmind.com)**

🇪🇸 Español · [🇬🇧 English](README.en.md)

Instalador para Windows que conecta **Claude Desktop** con el servidor MCP de **Home Assistant** (integración *Model Context Protocol Server*) en tu red local o por VPN, sin publicar Home Assistant en internet. Admite varias instancias (por ejemplo, dos casas). Cuando termina, Claude puede consultar el estado de tu casa y accionar las entidades que tengas expuestas a Assist.

## Cómo funciona el puente

```
Claude Desktop ──stdio──> node + mcp-remote ──HTTP(S) + token──> Home Assistant /api/mcp
```

La documentación oficial de Home Assistant describe la conexión de Claude mediante un conector personalizado con OAuth. Ese conector lo abren los servidores de Anthropic, así que no llega a una IP privada (`10.x`, `192.168.x`) ni a una VPN. Este script usa la otra vía: un puente local (`mcp-remote`) que corre en tu PC y se autentica con un **token de larga duración**.

## Requisitos

- Windows 10/11 con PowerShell 5.1 o superior
- Claude Desktop
- En cada Home Assistant: la integración **Model Context Protocol Server** y un **token de larga duración** (Perfil → Seguridad → Tokens de acceso de larga duración)
- Node.js LTS. Si falta, el script ofrece instalarlo con `winget`.

## Descarga

```powershell
New-Item -ItemType Directory -Path C:\mainmind\ClaudeHA -Force | Out-Null
Invoke-WebRequest https://raw.githubusercontent.com/mainmind83/PowerShell/main/ClaudeHA/Install-ClaudeHA.ps1 -OutFile C:\mainmind\ClaudeHA\Install-ClaudeHA.ps1
Unblock-File C:\mainmind\ClaudeHA\Install-ClaudeHA.ps1
```

Antes de ejecutar un script descargado de internet, léelo. Este modifica la configuración de Claude Desktop y guarda tokens en ella.

## Uso

```powershell
cd C:\mainmind\ClaudeHA
powershell -ExecutionPolicy Bypass -File .\Install-ClaudeHA.ps1
```

| Parámetro | Descripción |
|---|---|
| `-Lang es\|en` | Idioma de los mensajes. Si no se indica, detecta el idioma de Windows y pregunta. |
| `-WorkDir <ruta>` | Directorio de trabajo. Por defecto `C:\mainmind\ClaudeHA`. |
| `-Name <nombre> -Url <url>` | Configura solo esa instancia (el token se pide igualmente, oculto). La entrada se llama `ha-<nombre>`. |
| `-Remove <nombre>` | Quita una o varias instancias de la configuración. |
| `-ClaudeConfigPath` | Ruta exacta del `claude_desktop_config.json`. Si se indica, solo se modifica esa. |
| `-SkipChecks` | No hace peticiones a Home Assistant ni prueba el puente. |
| `-Force` | Reescribe las entradas y reinstala `mcp-remote` aunque estén al día. |

El token **nunca** se pasa por parámetro: se pide siempre con entrada oculta, para que no quede en el historial de PowerShell.

## Qué hace, paso a paso

1. **Directorio de trabajo.** Crea `C:\mainmind\ClaudeHA` si no existe.
2. **Node.js.** Lo localiza y, si falta, ofrece instalar Node.js LTS con `winget`.
3. **mcp-remote.** Lo instala en `WorkDir\node` (sin `npx` ni instalación global) y lo actualiza si hay versión nueva. Claude Desktop lanza `node.exe` con ruta absoluta: no depende del PATH ni descarga nada al arrancar, que era la causa de fallos con `npx`.
4. **Configuración de Claude Desktop.** Busca `claude_desktop_config.json` en todas las ubicaciones conocidas (`%APPDATA%\Claude`, la copia MSIX y `%LOCALAPPDATA%\Claude-Data`) y lista las instancias de Home Assistant ya configuradas. Detecta entradas con el token sin `Bearer `.
5. **Instancias.** Pide nombre, URL y token de cada instancia. Acepta `192.168.1.10`, `http://192.168.1.10:8123` o la URL completa con `/api/mcp`. Si pegas el token con `Bearer ` delante, lo quita: el script lo añade solo. En instancias existentes, Enter mantiene la URL y el token actuales.
6. **Comprobaciones.** Para cada instancia, **una sola petición por paso y sin reintentos**, para no disparar el bloqueo de IP de Home Assistant:
   - `GET /manifest.json` sin autenticar: comprueba que responde. Un 403 significa que **tu IP está bloqueada** (`ip_bans.yaml`).
   - `GET /api/` con el token: 401 indica un token incorrecto o revocado.
   - `POST /api/mcp` con `initialize`: 404 indica que falta la integración.
   - `tools/list`: cuenta las herramientas expuestas (informativo).
   Si un token falla, la entrada **no se guarda**. Si ya existía, ofrece quitarla, porque Claude la reintentaría hasta bloquearte. Si la instancia no responde (por ejemplo, con la VPN desconectada), pregunta si guardarla igualmente.
7. **Escritura.** Antes de escribir, si Claude Desktop está abierto, pide cerrarlo, porque al salir puede reescribir el fichero y perder los cambios. Hace una copia `.bak-fecha`, guarda en UTF-8 sin BOM, respeta el resto del fichero y verifica después que el JSON es válido y que las entradas quedaron bien.
8. **Prueba del puente.** Lanza `node` + `mcp-remote` exactamente como lo hará Claude Desktop y envía `initialize` por stdio. Si responde, Claude conectará. Solo se ejecuta con tokens ya validados, porque con un 401 `mcp-remote` intentaría OAuth y abriría el navegador.
9. **Seguridad.** Avisa si se usa HTTP sin cifrar hacia una dirección que no es de red local, si hay herramientas que accionan elementos sensibles (alarma, garaje, puertas, cerraduras) y si hay herramientas de alcance amplio (`call_action`, configuración, registros), que suelen indicar un token de administrador. Solo avisa, no cambia nada.
10. **Claude Desktop.** Comprueba si está en ejecución.

Al final muestra un **resumen** y los **siguientes pasos según el estado real**: reiniciar Claude solo si cambió la configuración, y desbloquear la IP, crear otro token o añadir la integración en las instancias que fallaron.

## Entrada que genera

```json
"ha-casa": {
  "command": "C:\\Program Files\\nodejs\\node.exe",
  "args": [
    "C:\\mainmind\\ClaudeHA\\node\\node_modules\\mcp-remote\\dist\\proxy.js",
    "http://192.168.1.10:8123/api/mcp",
    "--allow-http",
    "--header", "Authorization:${HA_AUTH}"
  ],
  "env": { "HA_AUTH": "Bearer eyJ..." }
}
```

- `--allow-http` solo se añade con HTTP hacia algo que no sea localhost (`mcp-remote` rechaza HTTP sin cifrar si no).
- El token va en `env` y no en `args`: en Windows, un espacio dentro de un argumento (`Bearer xxx`) se parte.

## Idempotencia

Se puede ejecutar tantas veces como se quiera. Cada ejecución vuelve a validar las instancias existentes y **repara** las entradas mal formadas (token sin `Bearer`, entradas antiguas con `npx`/`cmd /c`). Si no hay cambios, no toca ningún fichero.

### Problemas frecuentes

| Síntoma | Causa | Solución |
|---|---|---|
| `403: Forbidden` en todo | Home Assistant ha bloqueado la IP del PC tras varios intentos fallidos. | Cierra Claude Desktop, quita la IP de `/config/ip_bans.yaml`, reinicia Home Assistant y vuelve a ejecutar el script. |
| La entrada aparece como **Fallido** / *Connection closed* | Token sin `Bearer`, token revocado, Node.js ausente o fichero JSON roto. | Vuelve a ejecutar el script: lo detecta y lo corrige. |
| No aparece ningún servidor tras editar a mano | JSON inválido, o Claude Desktop sobrescribió el fichero al cerrarse. | Edita siempre con Claude Desktop cerrado (bandeja → Salir). |
| Una instancia por VPN falla al abrir Claude | La VPN no estaba conectada. | Conecta la VPN y reinicia Claude Desktop. |

## Seguridad

- Claude ve y controla **solo las entidades expuestas a Assist** (Ajustes → Asistentes de voz → Exponer). Revisa la lista y deja fuera alarma, cerraduras y portones si no quieres que Claude pueda accionarlos.
- Usa un **usuario dedicado sin permisos de administrador** para el token.
- Los tokens se guardan en **texto plano** en `claude_desktop_config.json`. No subas ese fichero a repositorios, OneDrive ni copias compartidas.
- Si tienes `ip_ban_enabled`, sube `login_attempts_threshold` a un valor razonable: un cliente mal configurado puede dejarte fuera de tu propio Home Assistant.
- No combines en la misma conversación este MCP con lectura de contenido externo (webs, correos): una inyección de prompt podría accionar dispositivos de tu casa.

## Limitaciones conocidas

- Con HTTPS y certificado autofirmado, las comprobaciones y `mcp-remote` fallarán. Usa HTTP en la red local o por VPN, o un certificado válido.
- Si una versión futura de Home Assistant deja de aceptar tokens de larga duración en `/api/mcp` (solo OAuth), el paso 6 lo detecta (`/api/` da 200 y `/api/mcp` da 401) y no guarda la entrada.

## Historial de versiones

| Versión | Cambios |
|---|---|
| 1.0.0 | Versión inicial: Node.js y `mcp-remote` locales, varias instancias, comprobaciones sin reintentos con detección de bloqueo de IP, reparación de entradas sin `Bearer`, prueba del puente por stdio, avisos de seguridad. |

## Licencia

MIT, como el resto del repositorio. [`mcp-remote`](https://github.com/geelen/mcp-remote) se descarga desde npm y conserva su propia licencia.
