#!/bin/bash
# LimpiezaMac — analiza y borra solo cosas que se vuelven a crear solas.
# Uso:
#   limpieza-mac.sh scan          -> una línea por elemento: id|nombre|bytes|detalle|app_abierta(0/1)
#   limpieza-mac.sh clean <id>... -> borra los elementos indicados (o "all")
#   limpieza-mac.sh free          -> bytes libres en el disco
# Nunca toca documentos, fotos, juegos, iCloud ni nada que pida contraseña.
# Instaladores y perfiles viejos de Figma van a la Papelera; el resto son cachés que se regeneran.

set -u
H="${HOME:?}"
LOG="$H/Library/Logs/LimpiezaMac.log"
AS="$H/Library/Application Support"
IDS="brave npm nodegyp xcode_derived xcode_devicesupport simuladores figma steam otras_apps instaladores"

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }

# Imprime una ruta por línea para cada elemento (solo las que existen).
paths_for() {
  case "$1" in
    brave)   echo "$H/Library/Caches/BraveSoftware" ;;
    npm)     echo "$H/.npm/_cacache"; echo "$H/.npm/_npx" ;;
    nodegyp) echo "$H/Library/Caches/node-gyp" ;;
    xcode_derived) echo "$H/Library/Developer/Xcode/DerivedData" ;;
    xcode_devicesupport)
      # Soporte de iPhones/iPads que no conectas desde hace más de 90 días
      [ -d "$H/Library/Developer/Xcode/iOS DeviceSupport" ] &&
        find "$H/Library/Developer/Xcode/iOS DeviceSupport" -mindepth 1 -maxdepth 1 -type d -mtime +90 ;;
    simuladores) : ;;  # se limpia con simctl (simuladores que ya no sirven)
    figma)
      local P="$AS/Figma/DesktopProfile" latest
      [ -d "$P" ] || return 0
      latest=$(ls "$P" | grep -E '^v[0-9]+$' | sed 's/^v//' | sort -n | tail -1)
      for d in "$P"/v*; do
        [ -d "$d" ] || continue
        if [ "$(basename "$d")" = "v$latest" ]; then
          for c in "Code Cache" "Cache" "DawnWebGPUCache" "GraphiteDawnCache" "GPUCache"; do echo "$d/$c"; done
        else
          echo "$d"   # perfil de una versión vieja de Figma
        fi
      done ;;
    steam) echo "$AS/Steam/config/htmlcache"; echo "$AS/Steam/appcache"; echo "$AS/Steam/logs" ;;
    otras_apps)
      echo "$AS/Swapface/Cache"; echo "$AS/Framer/Partitions/framer/Cache"
      echo "$AS/Framer/Partitions/framer/Code Cache"; echo "$AS/Google/DriveFS/Logs"
      echo "$AS/Google/DriveFS/cef_cache"; echo "$AS/AirDroid/Cache"
      echo "$AS/com.gamemac.www/steam-client/logs"; echo "$AS/CEF/User Data/component_crx_cache" ;;
    instaladores)
      # .dmg / .pkg de Descargas con más de 30 días
      find "$H/Downloads" -maxdepth 1 -type f \( -iname '*.dmg' -o -iname '*.pkg' \) -mtime +30 2>/dev/null ;;
  esac | while IFS= read -r p; do [ -e "$p" ] && echo "$p"; done
}

label_for() {
  case "$1" in
    brave) echo "Caché de Brave" ;;
    npm) echo "Caché de npm / npx" ;;
    nodegyp) echo "Caché de node-gyp" ;;
    xcode_derived) echo "Compilaciones de Xcode (DerivedData)" ;;
    xcode_devicesupport) echo "Soporte de Xcode para iPhones viejos (+90 días)" ;;
    simuladores) echo "Simuladores de iOS que ya no sirven" ;;
    figma) echo "Caché de Figma y perfiles viejos" ;;
    steam) echo "Caché de la tienda de Steam (no toca juegos)" ;;
    otras_apps) echo "Cachés de otras apps (Framer, Drive, AirDroid…)" ;;
    instaladores) echo "Instaladores .dmg/.pkg en Descargas (+30 días)" ;;
  esac
}

# Proceso que debe estar cerrado para limpiar sin riesgo
app_running() {
  case "$1" in
    brave) pgrep -f "Brave Browser.app/Contents/MacOS/Brave Browser" >/dev/null ;;
    figma) pgrep -f "Figma.app/Contents/MacOS/Figma" >/dev/null ;;
    steam) pgrep -f "steam_osx|Steam.app/Contents/MacOS" >/dev/null ;;
    xcode_derived|simuladores) pgrep -f "Xcode.app/Contents/MacOS/Xcode" >/dev/null ;;
    *) return 1 ;;
  esac
}

size_of() {
  local total=0 kb
  if [ "$1" = "simuladores" ]; then
    echo 0; return
  fi
  while IFS= read -r p; do
    kb=$(du -sk "$p" 2>/dev/null | awk '{print $1}')
    total=$(( total + ${kb:-0} ))
  done < <(paths_for "$1")
  echo $(( total * 1024 ))
}

scan() {
  local id bytes running n
  for id in $IDS; do
    bytes=$(size_of "$id")
    n=$(paths_for "$id" | grep -c . )
    running=0; app_running "$id" && running=1
    if [ "$id" = "simuladores" ]; then
      # Without Xcode, xcrun would pop up the "install developer tools" dialog: skip it.
      xcode-select -p >/dev/null 2>&1 || continue
      n=$(xcrun simctl list devices unavailable 2>/dev/null | grep -c "(unavailable")
      [ "$n" -gt 0 ] || continue
      echo "$id|$(label_for "$id")|0|$n simuladores|$running"
      continue
    fi
    [ "$bytes" -gt 1048576 ] || continue   # ignora lo que ocupa menos de 1 MB
    echo "$id|$(label_for "$id")|$bytes|$n carpetas/archivos|$running"
  done
}

clean_one() {
  local id="$1" p freed
  case " $IDS " in *" $id "*) ;; *) echo "desconocido: $id"; return 1 ;; esac
  if app_running "$id"; then
    echo "OMITIDO: $(label_for "$id") — cierra la app primero"; log "omitido $id (app abierta)"; return 0
  fi
  if [ "$id" = "simuladores" ]; then
    xcode-select -p >/dev/null 2>&1 || return 0
    xcrun simctl delete unavailable 2>/dev/null && echo "OK: $(label_for "$id")"; log "limpiado simuladores"; return 0
  fi
  freed=$(size_of "$id")
  paths_for "$id" | while IFS= read -r p; do
    # Protección: solo rutas dentro de tu carpeta de usuario y nunca la carpeta misma
    # Your own files (installers, old Figma profiles) go to the Trash, never straight to deletion.
    case "$p" in
      "$H"/?*)
        if [ "$id" = "instaladores" ] || [[ "$p" =~ /DesktopProfile/v[0-9]+$ ]]; then
          /usr/bin/trash "$p" >/dev/null 2>&1 || log "no se pudo mover a la Papelera: $p"
        else
          rm -rf "${p:?}"
        fi ;;
      *) log "ruta rechazada: $p" ;;
    esac
  done
  if [ "$id" = "npm" ]; then mkdir -p "$H/.npm/_cacache"; fi
  log "limpiado $id ($freed bytes)"
  echo "OK: $(label_for "$id") ($(( freed / 1048576 )) MB)"
}

case "${1:-scan}" in
  scan) scan ;;
  free) df -k / | awk 'NR==2 {print $4*1024}' ;;
  clean)
    shift
    [ "${1:-}" = "all" ] && set -- $IDS
    for id in "$@"; do clean_one "$id"; done ;;
  *) echo "uso: $0 scan|clean <id...>|all|free"; exit 1 ;;
esac
