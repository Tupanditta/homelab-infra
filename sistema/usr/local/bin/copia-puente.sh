#!/usr/bin/env bash
# Mejora 3: copia cifrada de lo importante, hasta tener el proyecto 3.
set -euo pipefail

USUARIO=tupanditta
DESTINO=/home/$USUARIO/copias-puente
CLAVE=/root/.copia-puente-pass
CONSERVAR=4                                     # copias que se quedan en el servidor
ARCHIVO="$DESTINO/homelab_$(date +%F_%H%M).tar.gz.gpg"

[ "$(id -u)" -eq 0 ] || { echo "Ejecútalo con sudo" >&2; exit 1; }
mkdir -p "$DESTINO"

# Coherencia (§3.4): parar los servicios con SQLite y arrancarlos siempre al salir
arrancar() {
  docker compose -f /opt/stacks/beszel/compose.yaml start beszel
  docker compose -f /opt/stacks/uptime-kuma/compose.yaml start
}
trap arrancar EXIT
docker compose -f /opt/stacks/uptime-kuma/compose.yaml stop
docker compose -f /opt/stacks/beszel/compose.yaml stop beszel

# Empaquetar y cifrar sin que el archivo sin cifrar toque el disco.
# tar devuelve 1 si un archivo cambió mientras lo leía: se acepta. 2 es un error de verdad.
set +e
tar --create --gzip --file=- --directory=/ \
    --warning=no-file-changed \
    --exclude=srv/data/lab-lifeng/disco.img \
    --exclude=srv/lifeng/.code-server \
    opt/stacks srv/data srv/lifeng etc \
  | gpg --batch --yes --pinentry-mode loopback --passphrase-file "$CLAVE" \
        --symmetric --cipher-algo AES256 --output "$ARCHIVO"
ESTADOS=("${PIPESTATUS[@]}")
set -e

if [ "${ESTADOS[0]}" -gt 1 ] || [ "${ESTADOS[1]}" -ne 0 ]; then
  echo "ERROR: tar=${ESTADOS[0]} gpg=${ESTADOS[1]}" >&2
  rm -f "$ARCHIVO"
  exit 1
fi

chown "$USUARIO:" "$ARCHIVO"
chmod 600 "$ARCHIVO"

# Retención: conservar solo las últimas $CONSERVAR en el servidor
ls -1t "$DESTINO"/homelab_*.tar.gz.gpg | tail -n +$((CONSERVAR + 1)) | xargs -r rm --

echo "OK: $ARCHIVO ($(du -h "$ARCHIVO" | cut -f1))"
