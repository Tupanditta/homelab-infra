# Recuperación: el homelab en una máquina nueva

Sirve para mudarse (Dell → mini-PC) y para un desastre (SSD muerto). Apunta cuánto tardas.
Comandos: `$` es el servidor; `PS>` es PowerShell en el PC.

## 0. Antes de empezar, ten a mano
- [ ] Pendrive de Ubuntu Server LTS (grabado con Rufus).
- [ ] La copia puente más reciente, en el PC: `%USERPROFILE%\OneDrive\copias-homelab`.
- [ ] Del gestor de contraseñas: *Copia puente homelab*, GitHub (con doble factor) y Tailscale.
- [ ] El PC con su llave SSH (`id_ed25519`).

## 1. Cerrar la máquina vieja (si todavía arranca)
PS> powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\copia-homelab.ps1"
$ sudo shutdown now
No la borres: si la nueva falla, se vuelve a encender y todo sigue como estaba.

## 2. Instalar Ubuntu Server
Mismas opciones que en la guía base: inglés, teclado español, disco entero sin LVM, ext4 y *OpenSSH server* marcado. Además:
- Nombre del servidor `homelab`, usuario `tuusuario`.
- Red, IPv4 **manual**: subred `192.168.1.0/24`, dirección `192.168.1.20`, puerta de enlace `192.168.1.1`, DNS `192.168.1.1,1.1.1.1`.
- En la BIOS: disco en AHCI y encender al volver la luz (paso 8).

## 3. Primer acceso desde el PC
PS> ssh-keygen -R 192.168.1.20
PS> ssh-keygen -R homelab
PS> type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh tuusuario@192.168.1.20 "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys"
PS> ssh tuusuario@192.168.1.20
La máquina nueva tiene otra huella SSH: por eso se borra la vieja. La tercera orden pide la contraseña del usuario, que todavía está permitida. Hasta el paso 7, usa siempre la IP: `homelab` apunta todavía a la máquina vieja en Tailscale.

## 4. Llave de GitHub y repositorio
$ ssh-keygen -t ed25519 -f ~/.ssh/github_homelab -N "" -C "homelab -> GitHub"
$ cat ~/.ssh/github_homelab.pub
En GitHub: homelab-infra → Settings → Deploy keys → Add deploy key. Título `homelab (<máquina>)`, marca **Allow write access**.
$ printf 'Host github.com\n    IdentityFile ~/.ssh/github_homelab\n    IdentitiesOnly yes\n' > ~/.ssh/config
$ chmod 600 ~/.ssh/config
$ git clone git@github.com:<usuario-github>/homelab-infra.git ~/homelab-infra

## 5. Preparar el sistema
$ ~/homelab-infra/instalar.sh
$ exit
Vuelve a entrar con `ssh tuusuario@192.168.1.20`. Desde aquí SSH ya no acepta contraseña: solo las llaves del repositorio (PC y móvil).

## 6. Restaurar secretos y datos
PS> scp "$env:USERPROFILE\OneDrive\copias-homelab\homelab_<fecha>.tar.gz.gpg" tuusuario@192.168.1.20:/tmp/
$ export GPG_TTY=$(tty)
$ sudo -v
$ gpg -d /tmp/homelab_<fecha>.tar.gz.gpg | sudo tar -xzf - -C / opt/stacks srv/data srv/lifeng etc/homelab
La contraseña es la **de la copia** (*Copia puente homelab*), no la de sudo.
$ sudo sh -c 'umask 077; cat > /root/.copia-puente-pass'
Pega la contraseña de la copia, pulsa Enter y después Ctrl+D.
$ sudo rm /tmp/homelab_*.tar.gz.gpg
$ gpgconf --kill gpg-agent
Comprobación: `ls /opt/stacks` muestra los 5 *stacks*, `sudo ls /etc/homelab` muestra `healthchecks.env` y `ntfy.env`, y `ls /srv/lifeng` muestra `proyectos`.

## 7. Tailscale
1. En login.tailscale.com/admin/machines, **borra la máquina vieja** `homelab`. Así la nueva se queda con el nombre, y la dirección del laboratorio de Lifeng no cambia.
2. $ sudo tailscale up       (abre el enlace que da e inicia sesión)
3. En el panel, en la máquina nueva: *Disable key expiry*.
4. $ sudo tailscale set --advertise-routes=192.168.1.20/32       (y apruébala en el panel: *Edit route settings*)
5. $ sudo tailscale funnel --bg 8080
Comprobación: `tailscale status` muestra `homelab`, y `tailscale funnel status` dice que Funnel está activo.

## 8. Lo que depende del hardware
- **Watchdog:** `sudo modprobe iTCO_wdt && sudo wdctl`. Si funciona:
  $ sudo install -D -m 644 ~/homelab-infra/sistema/etc/systemd/system.conf.d/watchdog.conf /etc/systemd/system.conf.d/watchdog.conf
  $ sudo systemctl enable cargar-watchdog.service
  Si no funciona (AMD u otro chipset), repite la mejora 1, F2 con el controlador de esta máquina.
- **Batería:** `ls /sys/class/power_supply/`. Si hay `BAT0`, activa `vigila-bateria.timer` en el paso 9.
- **Temperatura:** `sensors`. Si aparece `k10temp` en vez de `coretemp`, cambia `coretemp` por `k10temp` en `/usr/local/bin/vigila-temperatura.sh`.
- **Encender al volver la luz:** en la BIOS, *Wake on AC*, *Restore on AC Power Loss* o *After Power Failure → Power On*.

## 9. Arrancar
$ for d in /opt/stacks/*/; do (cd "$d" && docker compose up -d --build); done
$ sudo systemctl enable --now hc-vivo.timer hc-apagado.service vigila-temperatura.timer
$ sudo systemctl enable --now vigila-bateria.timer        # solo si hay batería
$ sudo reboot

## 10. Comprobación final
- [ ] Tras reiniciar, `docker ps` muestra los 9 contenedores `Up`.
- [ ] Uptime Kuma: todos los monitores en verde. Beszel muestra el servidor.
- [ ] healthchecks.io en verde.
- [ ] ntfy: `sudo sh -c '. /etc/homelab/ntfy.env && curl -fsS -o /dev/null -d "Prueba desde la máquina nueva" "$NTFY_URL"'` llega al móvil.
- [ ] Lifeng: `https://homelab.<tu-tailnet>.ts.net` pide la contraseña del portero, y sus archivos están.
- [ ] Desde el móvil con datos: SSH por Tailscale y los paneles.
- [ ] Desde el PC: `copia-homelab.ps1` hace una copia nueva.
- [ ] Apunta el tiempo total.

## 11. Después
- Ejecuta `sudo ~/homelab-infra/recoger.sh` y haz *commit*: los archivos de hardware (netplan, fstab…) han cambiado.
- Actualiza `estado-del-homelab.md`: el equipo, §1 y §7.
- Tras una semana sin problemas: en GitHub, borra la llave de despliegue de la máquina vieja. Antes de reutilizar o regalar el Dell, borra su disco.

## Vuelta atrás
Apaga la máquina nueva y enciende la vieja. En la vieja, ejecuta `sudo tailscale up`, porque la borraste del panel en el paso 7. Sus datos están como estaban al apagarla. Lo que se cambió en la nueva no está.
