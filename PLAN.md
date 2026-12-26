# Plan: historial de episodios desde Noctalia

## Objetivo

Permitir activar el servicio de notificaciones para carpetas de series configuradas desde Noctalia Shell. En el uso diario, cuando el usuario abre una carpeta de serie en Luciole, mostrar el último capítulo registrado para esa carpeta, pero solo si ya existe un registro previo.

## Alcance inicial

- En Noctalia Shell solo se configuran las carpetas para las que se activa el servicio de notificaciones.
- En el uso diario, Luciole es el gestor de archivos prioritario: el usuario abre allí una carpeta de serie. VLC es el reproductor de video previsto.
- La notificación se muestra únicamente si el archivo de estado contiene un capítulo registrado por la interfaz Lua de VLC para esa carpeta, al empezar a reproducirse.
- Si no hay un capítulo registrado, no se muestra ninguna notificación; ese caso corresponde a la primera vez que se va a ver la serie.
- Dolphin y Thunar son integraciones opcionales para detectar la apertura de carpetas desde el gestor de archivos; no son requisitos del primer entregable.
- Hyprland forma parte del entorno objetivo.
- VLC y Luciole cumplen papeles distintos: Luciole permite navegar carpetas y VLC reproduce videos.
- La configuración debe persistir las rutas de las carpetas seleccionadas.
- El proyecto debe poder instalarse fácilmente por otras personas que cumplan los requisitos.

## Flujo de usuario acordado

1. El usuario configura en Noctalia las carpetas para las que quiere activar las notificaciones.
2. En el uso diario, el usuario abre Luciole y navega a una carpeta de serie configurada.
3. Cuando empieza a reproducirse un video, la interfaz Lua de VLC registra el nombre exacto del archivo (con extensión) si está dentro de una carpeta configurada y actualiza el último capítulo asociado a esa ruta.
4. El servicio identifica la carpeta de Luciole desde los eventos de Hyprland y consulta el último capítulo guardado para esa ruta.
5. Si existe un registro, muestra una notificación similar a: “Estuviste viendo el capítulo [nombre del capítulo]”.
6. La notificación se muestra en cada entrada detectada a la carpeta; si no existe un registro, no muestra notificación.

**Por verificar técnicamente:** cómo observar de forma automática la carpeta actual de Luciole y cómo obtener un registro fiable del elemento actual de VLC. El requisito de producto es que la notificación dependa de un capítulo ya registrado; no se debe inventar un capítulo cuando el estado siga vacío.

## Modelo de configuración e historial propuesto

La idea del usuario se expresa como una asociación entre cada ruta configurada y su último capítulo:

```text
[MEDIA WATCHER]
/FOLDER/RUTA/ -> CAPITULE
```

Reglas propuestas a partir de esa idea:

- Al agregar una ruta en Noctalia, su último capítulo comienza vacío.
- Cuando VLC empieza a reproducir un video dentro de una carpeta configurada, el registro de esa ruta se actualiza con el nombre exacto del archivo, incluida la extensión.
- Cada vez que se entra a una carpeta configurada, se busca su último capítulo; si está vacío, no se notifica.
- Las carpetas configuradas son las únicas para las que se conserva estado.

### Archivos acordados

- Configuración: `~/.config/noctalia-media-watcher/media-watcher.conf`.
- Estado dinámico: `~/.config/noctalia-media-watcher/media-watcher-state.json`.
- Formato elegido: JSON para ambos archivos, sujeto a validar la lectura/escritura desde VLC Lua y Noctalia.
- La configuración contiene la lista de rutas habilitadas. El estado dinámico asocia cada ruta con su último capítulo y comienza sin capítulo registrado.

Ejemplo conceptual de configuración:

```json
{
  "folders": [
    "/home/user/Series/Serie A"
  ]
}
```

Ejemplo conceptual del estado:

```json
{}
```

Una ruta sin entrada en el estado equivale a un capítulo vacío. Cuando VLC empieza a reproducir un video que pertenece a una ruta habilitada, la interfaz Lua crea o actualiza `last_chapter` con el nombre exacto del archivo, incluida la extensión. No se debe actualizar el capítulo de una serie por un video fuera de sus límites de ruta.

**Nota de identidad:** el título de Luciole puede dar el nombre final de carpeta, pero no la ruta completa. No se debe asumir que Luciole impide nombres repetidos en todo el sistema: rutas diferentes pueden terminar en carpetas del mismo nombre. Para la detección por título, los nombres finales de las rutas configuradas deben ser únicos; las rutas completas siguen siendo las claves del historial.

## Investigación previa

**Estado:** investigación documental inicial, 2026-12-26. No se escribió código ni se modificaron las aplicaciones requeridas.

### Hallazgos verificados

| Área | Evidencia | Consecuencia para el diseño |
|---|---|---|
| Noctalia | La documentación oficial permite ajustes `string_list`, servicios sin interfaz (`[[service]]`), notificaciones y suscripción a eventos del compositor desde plugin API 54. | El plugin ofrece una lista de rutas en los ajustes y exporta el contrato JSON que consume VLC. El requisito mínimo de API para la suscripción es Noctalia 5.6.0. |
| Luciole | Luciole se documenta como gestor de archivos Wayland. Sus scripts personalizados se ejecutan manualmente desde un menú contextual; reciben la selección y, desde el menú de fondo, el directorio de trabajo es la carpeta visible. | El mecanismo documentado no avisa automáticamente cuando se navega a una carpeta. Un script contextual sería una alternativa manual, no cumpliría el flujo acordado. |
| Luciole D-Bus | El servicio `org.freedesktop.FileManager1` de Luciole documenta/implementa solicitudes entrantes (`ShowFolders`, `ShowItems`, `ShowItemProperties`). No es un evento de navegación de salida para observadores externos. | No se encontró por esta vía un evento público que el servicio de Noctalia pueda escuchar para conocer cada carpeta visitada. |
| VLC | El código actual de VLC marca `qt-recentplay` y `qt-recentplay-filter` como opciones obsoletas. | No conviene diseñar el historial alrededor de una opción de configuración interna sin fijar versión y verificar dónde persiste los elementos recientes. |
| VLC Lua | VLC 3.0.24 local incluye Lua 5.1, el módulo `dkjson`, el estado de la lista y la URI del elemento actual. En Linux busca interfaces en `~/.local/share/vlc/lua/intf/` y módulos propios bajo `intf/modules/`. | La interfaz Lua adicional consulta el inicio de reproducción y escribe el archivo de estado sin reemplazar la interfaz gráfica. |
| Hyprland | `openwindow` incluye dirección, workspace, clase y título; `windowtitlev2` incluye dirección y título. Noctalia puede suscribirse a estos eventos desde un servicio de plugin. | El servicio filtra Luciole por clase y compara el nombre final del título con rutas configuradas únicas. |
| Título de Luciole | La configuración documentada usa `show_folder_in_title = true` por defecto y pone el nombre de la carpeta en el título (ejemplo: `Downloads - Luciole`). | El título puede permitir reconocer el nombre final de carpeta. Las rutas configuradas deben tener nombres finales únicos para que el evento se pueda asociar sin ambigüedad. |
| Distribución | Noctalia Settings → Plugins permite añadir fuentes Git o rutas locales. Una fuente requiere `catalog.toml` en la raíz y cada plugin en una subcarpeta cuyo nombre coincide con el sufijo del ID. Git sources privadas no son interactivas y la configuración documentada no indica una selección de rama. | El catálogo del repositorio permite `s74rk1113r/media-watcher`; usar Path para el checkout local y Git cuando el catálogo esté en la revisión que Noctalia obtiene, con credenciales válidas. |

### Referencias

- [Noctalia — Manifest & Settings](https://docs.noctalia.dev/noctalia/plugins/development/manifest/)
- [Noctalia — Runtime API](https://docs.noctalia.dev/noctalia/plugins/development/runtime-api/)
- [Noctalia — Workflow & Publishing](https://docs.noctalia.dev/noctalia/plugins/development/workflow/)
- [Luciole — Custom scripts](https://docs.noctalia.dev/luciole/scripts/)
- [Luciole — Configuration](https://docs.noctalia.dev/luciole/configuration/)
- [Luciole — implementación de FileManager1](https://github.com/noctalia-dev/luciole/blob/main/src/app/file_manager_service.cpp)
- [Luciole 1.2.0 — sincronización del título de ventana](https://github.com/noctalia-dev/luciole/blob/v1.2.0/src/app/workspace_application.cpp)
- [Hyprland — eventos IPC](https://github.com/hyprwm/hyprland-wiki/blob/main/content/ipc/_index.md)
- [VLC — opciones actuales de la interfaz Qt](https://github.com/videolan/vlc/blob/master/modules/gui/qt/qt.cpp)
- [VLC — API Lua](https://github.com/videolan/vlc/blob/master/share/lua/README.txt)
- [VLC — interfaces Lua](https://github.com/videolan/vlc/blob/master/share/lua/intf/README.txt)

### Camino técnico propuesto y límite actual

1. Implementar Noctalia como plugin con ajuste de carpetas y servicio de notificaciones.
2. Suscribir el servicio a eventos Hyprland: `openwindow` para ventanas nuevas y `windowtitlev2` para cambios de título al navegar entre carpetas. Filtrar por la clase de Luciole; `openwindow` se parsea como dirección, workspace, clase y título.
3. Normalizar el título de Luciole y compararlo con los nombres de las carpetas configuradas. Si más de una ruta configurada tiene el mismo nombre de carpeta, no notificar por coincidencia ambigua.
4. Instalar/habilitar una interfaz Lua de VLC que observe el elemento actual, compruebe que su ruta pertenece a una carpeta configurada y actualice el último capítulo de esa ruta en el archivo de estado.
5. Notificar solo cuando coincidan una carpeta configurada sin ambigüedad y un capítulo registrado.

**Límites:** `openwindow` por sí solo no detecta navegación dentro de una ventana ya abierta; se escucha también `windowtitlev2`. Hyprland no envía un estado inicial de ventanas al suscribirse, así que el servicio consulta `hyprctl -j clients` para clasificar ventanas existentes sin notificar durante el arranque. En la versión de Luciole inspeccionada, la ventana solo cambia su título si el nuevo texto difiere del título actual; por eso una activación de pestaña que conserve el mismo título puede no emitir un evento. El usuario aceptó esta limitación para 0.1. El título no proporciona la ruta completa, así que los nombres finales configurados deben ser únicos.

### Verificación de Luciole y el evento de título

- Entorno disponible para investigación: Hyprland 0.57.2, Luciole 1.2.0, VLC 3.0.24 y Noctalia 5.8.0.
- En el código de Luciole 1.2.0, el título de la ventana se calcula a partir de la carpeta de la pestaña/panel activo cuando `show_folder_in_title` está habilitado; el valor predeterminado es habilitado.
- Luciole solo llama a `setTitle` cuando el nuevo texto difiere del título actual. Hyprland documenta `windowtitlev2` cuando cambia el título e incluye el nuevo título.
- La instalación local de VLC expone módulos Lua y opciones `--extraintf` / `--lua-intf`, lo que permite cargar una interfaz Lua adicional sin reemplazar la interfaz gráfica.
- **Conclusión:** el enfoque detecta navegación que produce un título distinto, pero no garantiza un evento por cada activación si dos vistas producen el mismo título. El servicio Noctalia está implementado; queda pendiente comprobar su comportamiento en la sesión gráfica con Luciole activo.

## Tareas

### T1 — Validar detección por eventos y resolver ambigüedades

- Probar en el entorno objetivo que los cambios de carpeta de Luciole cambian su título y producen `windowtitlev2`.
- Confirmar cómo se cumple “cada entrada” cuando Luciole no cambia el título (por ejemplo, activar una pestaña cuyo título coincide con el anterior).
- Definir cómo identificar la clase de Luciole y extraer el nombre de carpeta del título sin falsos positivos.
- Definir cómo descubrir ventanas Luciole que ya estén abiertas al iniciar/reconectar el servicio, ya que la suscripción no incluye una instantánea inicial.
- Validar y rechazar en la configuración dos rutas cuyo nombre final sea igual, aunque sus directorios padres sean distintos.
- Definir qué hacer si el usuario desactiva `show_folder_in_title`.
- Propuesta por validar: si el archivo desaparece después de registrarse, conservar el último nombre hasta que VLC reproduzca otro capítulo de esa ruta.
- No deduplicar: cada entrada detectada a una carpeta configurada con un capítulo registrado muestra una notificación.

**Criterio de salida:** el evento y el mapeo a carpeta están validados, incluidos títulos ambiguos. Se conserva la regla acordada: sin capítulo previamente registrado, no hay notificación.

### T2 — Verificar interfaces y compatibilidad

- Consultar documentación vigente de plugins, ajustes, extensiones y notificaciones de Noctalia Shell.
- Verificar que VLC puede observar el inicio de reproducción mediante la interfaz Lua y actualizar de forma segura el estado por ruta configurada.
- Verificar los eventos `openwindow` y `windowtitlev2` de Hyprland con la versión objetivo de Luciole y la suscripción de Noctalia.
- Confirmar compatibilidad de la suscripción de eventos de Noctalia con la versión objetivo de Hyprland, incluyendo inicio tardío y reconexión.
- Registrar versiones mínimas y sistemas compatibles; separar requisitos obligatorios de opcionales.

**Criterio de salida:** hay evidencia documentada para cada interfaz necesaria y una lista explícita de compatibilidad.

### T3 — Diseñar configuración y modelo de historial

- Validar lectura/escritura JSON compartida entre Noctalia y VLC Lua, incluyendo actualizaciones seguras del estado.
- Definir ubicación y validación de las rutas configuradas.
- Definir cómo se relaciona una carpeta con una serie y con su episodio reproducido.
- Definir persistencia, actualización y recuperación ante configuración inválida o archivos movidos.

**Criterio de salida:** esquema y reglas documentados, incluidos ejemplos y errores esperados.

### T4 — Diseñar arquitectura e integración

- Separar ajustes de Noctalia, servicio de historial, señal de navegación de Luciole, fuente de historial de VLC y notificaciones.
- Especificar el contrato entre componentes y el ciclo de vida del servicio.
- Mantener Dolphin y Thunar fuera del camino obligatorio, con una interfaz de extensión prevista si resulta viable.

**Criterio de salida:** diagrama o descripción de componentes, eventos y contratos; sin depender de una integración no verificada.

### T5 — Definir instalación y experiencia de uso

- Empaquetar el plugin como fuente Git de Noctalia con `catalog.toml` y documentar cómo añadir, actualizar y quitar la fuente.
- Mantener `install.sh` / `uninstall.sh` para la interfaz Lua de VLC; no copiar ni quitar el plugin administrado por Noctalia. Conservar configuración e historial y no borrar videos.
- Documentar dependencias, configuración inicial y solución de problemas.
- Definir cómo se valida que la instalación funciona en un entorno limpio.

**Criterio de salida:** una persona objetivo puede instalar, configurar, probar y quitar el plugin siguiendo instrucciones reproducibles.

### T6 — Preparar plan de implementación y verificación

- Convertir las decisiones confirmadas en unidades de implementación pequeñas.
- Definir pruebas para configuración, asociación carpeta/episodio, evento de navegación de Luciole, lectura del historial de VLC y notificaciones.
- Definir pruebas de instalación y compatibilidad, incluyendo ausencia de reproductor o historial.

**Criterio de salida:** cada requisito tiene una tarea de implementación y una comprobación observable.

## Decisiones pendientes

| Tema | Estado |
|---|---|
| Momento y contenido de la notificación | Acordado: en cada entrada detectada a una carpeta configurada, si hay historial; el capítulo mostrado es el nombre exacto del archivo, incluida la extensión |
| Comportamiento sin historial | Acordado: no mostrar notificación |
| Detección de navegación en Luciole | Implementada con `openwindow` + `windowtitlev2`; el cambio de título idéntico sigue sin detectarse y falta una prueba en sesión gráfica |
| Archivos de configuración/estado | Acordados: `media-watcher.conf` y `media-watcher-state.json` en `~/.config/noctalia-media-watcher/`; exportación Noctalia e interfaz Lua implementadas |
| Implementación | Plugin Noctalia e interfaz Lua de VLC implementados; fuente Git de Noctalia e instalador independiente de VLC en implementación |
| Desinstalación | `uninstall.sh` retira la interfaz Lua de VLC y conserva el plugin administrado por Noctalia, configuración e historial |
| Requisitos obligatorios y opcionales finales | Pendiente de verificación |
| Mecanismo de distribución | Fuente Path o Git desde Settings → Plugins, con catálogo en raíz; Git privado requiere acceso no interactivo y no documenta selector de rama |

## Límite de esta fase

La implementación se realiza en `feat/media-watcher-implementation`; el progreso, especificaciones y comprobaciones se registran en `odd/tasks/media-watcher.md`. El plugin Noctalia y la interfaz Lua están implementados. Hay pruebas aisladas de servicio, ruta/estado y carga real de la interfaz de VLC. La integración de notificaciones en la sesión Noctalia y la grabación durante una reproducción real todavía necesitan validación manual; el empaquetado como fuente Git de Noctalia y la instalación/desinstalación de VLC están en curso.
