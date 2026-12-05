#!/usr/bin/env bash
# Mejora 1: avisa de los cortes de luz y apaga de forma ordenada con poca batería.
set -euo pipefail

source /etc/homelab/ntfy.env                 # NTFY_URL
BAT=/sys/class/power_supply/BAT0
UMBRAL=15                                    # % de batería al que se apaga
SIN_LUZ=/run/homelab-sin-corriente           # marca: ya se avisó de este corte
POR_BATERIA=/run/apagado-por-bateria         # marca: hc-apagado no debe pausar el check

# Si se retira la batería (por ejemplo, porque se hincha), no hay nada que vigilar
[ -d "$BAT" ] || exit 0

ESTADO=$(cat "$BAT/status")
CARGA=$(cat "$BAT/capacity")

avisar() {   # $1 título, $2 prioridad, $3 mensaje. Si no hay red, no pasa nada
  curl -fsS -m 10 -o /dev/null -H "Title: $1" -H "Priority: $2" -d "$3" "$NTFY_URL" || true
}

if [ "$ESTADO" = "Discharging" ]; then
  if [ ! -e "$SIN_LUZ" ]; then
    touch "$SIN_LUZ"
    avisar "Corte de luz" high "El homelab funciona con batería (${CARGA} %)."
  fi
  if [ "$CARGA" -le "$UMBRAL" ]; then
    touch "$POR_BATERIA"
    avisar "Apagando por batería" urgent "Batería al ${CARGA} %. Se apaga ahora; volverá a encenderse cuando vuelva la luz."
    systemctl poweroff
  fi
elif [ -e "$SIN_LUZ" ]; then
  rm -f "$SIN_LUZ"
  avisar "Luz recuperada" default "El homelab vuelve a estar enchufado (${CARGA} %)."
fi
