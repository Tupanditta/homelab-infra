#!/usr/bin/env bash
# Aviso temprano de temperatura de CPU. El de 85 °C sigue en Beszel.
set -euo pipefail

UMBRAL=55        # °C: avisar por encima
NORMAL=50        # °C: dar por resuelto por debajo (evita avisos en bucle)
MINUTOS=3        # lecturas seguidas por encima antes de avisar
ESTADO="${STATE_DIRECTORY:?}/estado"   # "contador avisado"

# Temperatura más alta de los núcleos (coretemp), en °C
MAX=0
for d in /sys/class/hwmon/hwmon*; do
  [ "$(cat "$d/name")" = coretemp ] || continue
  for t in "$d"/temp*_input; do
    v=$(( $(cat "$t") / 1000 ))
    if (( v > MAX )); then MAX=$v; fi
  done
done
if (( MAX == 0 )); then echo "No encuentro coretemp" >&2; exit 1; fi

CONTADOR=0
AVISADO=no
if [ -f "$ESTADO" ]; then read -r CONTADOR AVISADO < "$ESTADO"; fi

avisar() {   # $1 título, $2 prioridad, $3 mensaje. Si no hay red, no pasa nada
  curl -fsS -m 10 -o /dev/null -H "Title: $1" -H "Priority: $2" -d "$3" "$NTFY_URL" || true
}

if (( MAX > UMBRAL )); then
  CONTADOR=$(( CONTADOR + 1 ))
  if [ "$AVISADO" = no ] && (( CONTADOR >= MINUTOS )); then
    AVISADO=si
    avisar "Temperatura: ${MAX} °C" default "La CPU lleva ${MINUTOS} min por encima de ${UMBRAL} °C."
  fi
else
  CONTADOR=0
  if [ "$AVISADO" = si ] && (( MAX < NORMAL )); then
    AVISADO=no
    avisar "Temperatura normal" low "La CPU ha bajado a ${MAX} °C."
  fi
fi
echo "$CONTADOR $AVISADO" > "$ESTADO"
