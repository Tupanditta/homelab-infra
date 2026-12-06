#!/usr/bin/env bash
# Mejora 6: prepara un Ubuntu Server recién instalado para el homelab.
# No toca la red ni lo que depende del hardware, y no trae secretos ni datos:
# eso está en RECUPERACION.md. Se puede ejecutar más de una vez.
set -euo pipefail
shopt -s nullglob

S="$(cd "$(dirname "$0")" && pwd)/sistema"
USUARIO="$(id -un)"

[ "$(id -u)" -ne 0 ] || { echo "Ejecútalo con tu usuario, sin sudo: ya lo pide cuando hace falta" >&2; exit 1; }
[ -s "$S/home/$USUARIO/.ssh/authorized_keys" ] || { echo "Falta $S/home/$USUARIO/.ssh/authorized_keys: sin él te quedarías fuera" >&2; exit 1; }
sudo -v

CAMBIADO=0
poner() {   # $1 permisos, $2 origen, $3 destino. Solo copia si es distinto
  if ! sudo cmp -s "$2" "$3"; then
    sudo install -D -m "$1" "$2" "$3"
    CAMBIADO=1
  fi
}

echo "== 1. Llaves SSH autorizadas (PC y móvil)"
install -d -m 700 ~/.ssh
install -m 600 "$S/home/$USUARIO/.ssh/authorized_keys" ~/.ssh/authorized_keys

echo "== 2. Paquetes y zona horaria"
sudo apt-get update
sudo apt-get -y full-upgrade
sudo apt-get install -y htop lm-sensors smartmontools sysstat stress-ng ethtool shellcheck git curl ca-certificates kitty-terminfo
sudo snap install gitleaks
sudo timedatectl set-timezone Europe/Madrid

echo "== 3. Docker (repositorio oficial, como en la guía base B10)"
if ! command -v docker >/dev/null; then
  sudo install -m 0755 -d /etc/apt/keyrings
  sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  sudo chmod a+r /etc/apt/keyrings/docker.asc
  sudo tee /etc/apt/sources.list.d/docker.sources >/dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Signed-By: /etc/apt/keyrings/docker.asc
EOF
  sudo apt-get update
  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
sudo usermod -aG docker "$USUARIO"
CAMBIADO=0
poner 644 "$S/etc/docker/daemon.json" /etc/docker/daemon.json
if [ "$CAMBIADO" = 1 ]; then sudo systemctl restart docker; fi

echo "== 4. Tailscale (el inicio de sesión es a mano: RECUPERACION.md, paso 7)"
if ! command -v tailscale >/dev/null; then
  curl -fsSL https://tailscale.com/install.sh | sudo sh
fi

echo "== 5. SSH: solo con llave"
CAMBIADO=0
poner 644 "$S/etc/ssh/sshd_config.d/10-hardening.conf" /etc/ssh/sshd_config.d/10-hardening.conf
if [ "$CAMBIADO" = 1 ]; then
  sudo sshd -t
  sudo systemctl reload ssh
fi

echo "== 6. Tapa, kernel.panic y demás sysctl"
poner 644 "$S/etc/systemd/logind.conf" /etc/systemd/logind.conf
for f in "$S"/etc/sysctl.d/*.conf; do poner 644 "$f" "/etc/sysctl.d/$(basename "$f")"; done
sudo sysctl --system >/dev/null

echo "== 7. Firewall (guía base B8)"
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from 192.168.1.0/24 to any port 22 proto tcp
sudo ufw allow in on tailscale0 to any port 22 proto tcp
sudo ufw --force enable

echo "== 8. Scripts y unidades de systemd (se activan después de restaurar los secretos)"
for f in "$S"/usr/local/bin/*.sh; do poner 755 "$f" "/usr/local/bin/$(basename "$f")"; done
sudo chmod 700 /usr/local/bin/copia-puente.sh
for f in "$S"/etc/systemd/system/*.service "$S"/etc/systemd/system/*.timer; do
  poner 644 "$f" "/etc/systemd/system/$(basename "$f")"
done
sudo systemctl daemon-reload

echo "== 9. Laboratorio de Lifeng: usuario y disco vacío (los archivos vienen de la copia)"
getent group lifeng >/dev/null || sudo groupadd --gid 2000 lifeng
id lifeng >/dev/null 2>&1 || sudo useradd --uid 2000 --gid 2000 --no-create-home --shell /usr/sbin/nologin lifeng
IMG=/srv/data/lab-lifeng/disco.img
sudo mkdir -p /srv/data/lab-lifeng /srv/lifeng
if [ ! -e "$IMG" ]; then
  sudo fallocate -l 1G "$IMG"
  sudo mkfs.ext4 -q -m 0 -L lifeng "$IMG"
fi
if ! grep -q "^$IMG " /etc/fstab; then
  sudo cp /etc/fstab /etc/fstab.bak
  echo "$IMG  /srv/lifeng  ext4  loop,nosuid,nodev,noatime  0  2" | sudo tee -a /etc/fstab >/dev/null
  sudo systemctl daemon-reload
fi
mountpoint -q /srv/lifeng || sudo mount /srv/lifeng

echo
echo "Hecho. Sal de la sesión SSH, vuelve a entrar (por el grupo docker) y sigue con RECUPERACION.md, paso 6."
