#!/usr/bin/env bash
# Mejora 6: copia al repositorio la configuración del homelab, sin datos ni secretos.
# Primera barrera: solo entra lo que está en estas listas.
set -euo pipefail
shopt -s nullglob

USUARIO=tupanditta
REPO=/home/$USUARIO/homelab-infra

# Archivos sueltos del sistema. Un patrón que no encuentra nada desaparece sin aviso;
# una ruta fija que no existe da un aviso.
SISTEMA=(
  /etc/ssh/sshd_config.d/10-hardening.conf
  /etc/systemd/logind.conf
  /etc/docker/daemon.json
  /etc/sysctl.d/90-homelab-*.conf
  /etc/systemd/system.conf.d/watchdog.conf
  /etc/systemd/system/hc-*.service
  /etc/systemd/system/hc-*.timer
  /etc/systemd/system/vigila-*.service
  /etc/systemd/system/vigila-*.timer
  /etc/systemd/system/cargar-watchdog.service
  /etc/netplan/*.yaml
  /etc/fstab
  /usr/local/bin/*.sh
  "/home/$USUARIO/.ssh/authorized_keys"
)
# De cada carpeta de /opt/stacks, solo estos archivos (y config/*.yaml, de Homepage)
EN_CADA_STACK=( compose.yaml Dockerfile Caddyfile )

[ "$(id -u)" -eq 0 ] || { echo "Ejecútalo con sudo" >&2; exit 1; }

# Empezar de cero: lo que borres del servidor desaparece también del repositorio
rm -rf "$REPO/sistema" "$REPO/stacks"
mkdir -p "$REPO/sistema" "$REPO/stacks"

for f in "${SISTEMA[@]}"; do
  if [ -f "$f" ]; then cp --parents "$f" "$REPO/sistema/"; else echo "Aviso: no existe $f"; fi
done

# Secretos del sistema: solo los nombres de las claves, con el valor vacío
for f in /etc/homelab/*.env; do
  mkdir -p "$REPO/sistema/etc/homelab"
  sed -E 's/=.*/=/' "$f" > "$REPO/sistema/etc/homelab/$(basename "$f").example"
done

for d in /opt/stacks/*/; do
  n=$(basename "$d")
  mkdir -p "$REPO/stacks/$n"
  for f in "${EN_CADA_STACK[@]}"; do
    if [ -f "$d$f" ]; then cp "$d$f" "$REPO/stacks/$n/"; fi
  done
  for f in "$d"config/*.yaml; do
    mkdir -p "$REPO/stacks/$n/config"
    cp "$f" "$REPO/stacks/$n/config/"
  done
  if [ -f "$d.env" ]; then sed -E 's/=.*/=/' "$d.env" > "$REPO/stacks/$n/.env.example"; fi
done

# Referencia para la mudanza: qué paquetes instalaste a mano y qué reglas tiene el firewall
apt-mark showmanual > "$REPO/sistema/paquetes.txt"
ufw status verbose > "$REPO/sistema/ufw.txt"

chown -R "$USUARIO:" "$REPO/sistema" "$REPO/stacks"

# Tercera barrera, versión rápida (gitleaks es la de verdad): líneas con pinta de secreto
if grep -rInE '(pass|secret|token|key|hash)[a-z_]*[[:space:]]*[=:][[:space:]]*[^$[:space:]]' \
     "$REPO/sistema" "$REPO/stacks"; then
  echo "REVISA las líneas de arriba antes de hacer commit." >&2
fi

echo
sudo -u "$USUARIO" git -C "$REPO" status --short
