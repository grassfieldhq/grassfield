# Spike: Grassfield Connect's engine (ADR-0093)

The bench behind the "Evidence" section of `docs/decisions/ADR-0093-grassfield-connect.md`: two pretend computers and a
pretend phone, to see what KDE Connect does without Plasma, over D-Bus, on Wayland. Nothing here is installed or imported.

- `session.sh`: a private bus, a headless sway and `kdeconnectd`, as an unprivileged user. It refuses to run outside a container.
- `fake-phone.py`: a phone that pairs, then sends a battery level, a notification and an incoming call.

## Run it

Run on a throwaway machine, never on a computer someone works on. The image is `archlinux:latest` with
`kdeconnect sway wl-clipboard dbus python-cryptography`, committed under a name of your own (`gfkdc` below).

```sh
docker network create gfnet
for n in k1 k2; do
  docker run -d --name $n --hostname $n --network gfnet -v "$PWD/spikes/connect:/spike:ro" gfkdc sleep infinity
  docker exec $n bash -c 'useradd -m u; install -d -o u -m 700 /run/u; setcap -r /usr/bin/sway'
  docker exec -u u -e HOME=/home/u -e XDG_RUNTIME_DIR=/run/u $n /spike/session.sh
  sleep 2   # one after the other: see "Two starts at once" in the ADR
done
# In k1, as u:  . ~/env.sh; call $K/devices/$(peer k2) org.kde.kdeconnect.device.requestPairing
# In k2, as u:  . ~/env.sh; call $K/devices/$(peer k1) org.kde.kdeconnect.device.acceptPairing
# In k2:        python3 /spike/fake-phone.py k1 <k1's selfId>      then acceptPairing for "Test phone" in k1
```

What it does not show: a real phone, Hyprland, Bluetooth, a firewall, Wi-Fi.
