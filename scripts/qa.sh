#!/bin/bash
# QA de Isla: compila, prueba, abre la app y la vigila. Sale 0 = APROBADO, 1 = RECHAZADO.
# Variables: QA_SECS (segundos de prueba, 20 por defecto).
set -u
cd "$(dirname "$0")/.."
SECS=${QA_SECS:-20}
CPU_MAX=1.0   # % de CPU promedio en reposo
MEM_MAX_MB=150
CPU_ACTIVE_MAX=5.0  # % con la actividad compacta animándose

fail() { echo "RECHAZADO: $1"; [ -n "${PID:-}" ] && kill "$PID" 2>/dev/null; exit 1; }

echo "== Compilando (advertencias = error)"
swift build -Xswiftc -warnings-as-errors 2>&1 | tail -15
[ "${PIPESTATUS[0]}" -eq 0 ] || fail "no compila"

echo "== Pruebas"
swift test -Xswiftc -warnings-as-errors 2>&1 | tail -8
[ "${PIPESTATUS[0]}" -eq 0 ] || fail "fallan las pruebas"

# CPU seconds a process has used ("M:SS.ss" from ps). %cpu from ps is a decaying average that still
# carries the startup spike, so we measure the CPU time spent inside the window instead.
cpu_secs() { LC_ALL=C ps -o time= -p "$1" | awk -F: '{print $1*60 + $2}'; }
# Percent of one core used between two cpu_secs readings over $3 seconds.
cpu_pct() { awk -v a="$1" -v b="$2" -v t="$3" 'BEGIN{printf "%.2f", (b - a) / t * 100}'; }
over() { awk -v c="$1" -v m="$2" 'BEGIN{exit !(c > m)}'; }
# Percent of one core $PID uses over $1 seconds, checking every second that it's still alive ($2 = what's running).
measure() {
  local start; start=$(cpu_secs "$PID")
  # Runs inside $(...): a crash exits with 1 and the caller fails the whole run.
  for _ in $(seq "$1"); do sleep 1; kill -0 "$PID" 2>/dev/null || exit 1; done
  cpu_pct "$start" "$(cpu_secs "$PID")" "$1"
}
# Measures, and if it goes over $3, measures again up to 2 more times and keeps the lowest: a spike from
# something else on the Mac (indexing, a build) doesn't repeat, while a real cost in Isla shows up every time.
measure_steady() {
  local best; best=$(measure "$1" "$2") || exit 1
  for try in 2 3; do
    over "$best" "$3" || break
    echo "  ${best}% (carga del sistema $(sysctl -n vm.loadavg | awk "{print \$2}")): repito por si fue un pico ajeno ($try/3)" >&2
    local again; again=$(measure "$1" "$2") || exit 1
    over "$best" "$again" && best=$again
  done
  echo "$best"
}

echo "== Ejecutando ${SECS}s"
MARK=$(mktemp)
"$(swift build --show-bin-path)/Isla" &
PID=$!
sleep 3
kill -0 "$PID" 2>/dev/null || fail "se cerró al arrancar"

STARTED=$(date +%s)
cpu=$(measure_steady "$SECS" "durante la prueba" "$CPU_MAX") || fail "se cerró durante la prueba"
mem=$(( $(ps -o rss= -p "$PID") / 1024 ))
logs=$(log show --last "$(( $(date +%s) - STARTED + 5 ))s" --predicate "processID == $PID AND messageType == fault" --style compact 2>&1) \
  || fail "no se pudo leer el log del sistema"
faults=$(echo "$logs" | grep -c " Fa " || true)
kill "$PID"; PID=""

crash=$(find ~/Library/Logs/DiagnosticReports -name 'Isla*' -newer "$MARK" 2>/dev/null | head -1)
rm -f "$MARK"

echo "CPU promedio: ${cpu}%  (máx ${CPU_MAX}%)"
echo "Memoria: ${mem} MB  (máx ${MEM_MAX_MB} MB)"
echo "Fallos en el log del sistema: ${faults}"
[ "$faults" -eq 0 ] || fail "fallos (faults) en el log del sistema"
[ -z "$crash" ] || fail "reporte de cierre inesperado: $crash"
over "$cpu" "$CPU_MAX" && fail "CPU en reposo demasiado alta"
[ "$mem" -le "$MEM_MAX_MB" ] || fail "memoria demasiado alta"
for ACTIVITY in ISLA_STOPWATCH ISLA_TIMER ISLA_MUSIC ISLA_CALENDAR ISLA_STORAGE; do
echo "== Con $ACTIVITY (actividad compacta) 10s"
env "$ACTIVITY=1" "$(swift build --show-bin-path)/Isla" &
PID=$!
sleep 4
busy=$(measure_steady 6 "con $ACTIVITY activo" "$CPU_ACTIVE_MAX") || fail "se cerró con $ACTIVITY activo"
kill "$PID"; PID=""
echo "CPU con actividad: ${busy}%  (máx ${CPU_ACTIVE_MAX}%)"
over "$busy" "$CPU_ACTIVE_MAX" && fail "CPU con actividad demasiado alta ($ACTIVITY)"
done
echo "APROBADO"
