#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

# Sprawdza zamontowaną partycję Zigbee i konfiguruje nową instalację bez nadpisywania danych sieci.
if [[ $# != 2 ]]; then
    printf 'Użycie: bash %s PARTYCJA_ROOT ALIAS_PMG24\n' "$0" >&2
    exit 2
fi
root="$(realpath -e -- "$1")"
port="$2"
scripts="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
converter_dir="$scripts"
if [[ ! -s "$converter_dir/install-converter.sh" ]]; then
    converter_dir="$scripts/../../../../ESP32/OpenRoomNode/tools/zigbee"
fi
for file in install-converter.sh openroom-zb.mjs 20-openroom-converter.conf; do
    if [[ ! -s "$converter_dir/$file" ]]; then
        printf 'Brakuje pliku konwertera: %s\n' "$converter_dir/$file" >&2
        exit 1
    fi
done
command -v mosquitto_passwd >/dev/null || {
    printf 'Brakuje mosquitto_passwd na Ubuntu (pakiet mosquitto).\n' >&2
    exit 1
}
[[ "$root" != / && "$port" =~ ^/dev/serial/by-id/usb-SONOFF_[A-Za-z0-9._:+-]+$ ]]
mountpoint -q -- "$root"
sudo test -f "$root/etc/zigbee-router-image"
for path in opt/zigbee2mqtt var/lib/zigbee2mqtt etc/mosquitto/openroom.passwd; do
    if sudo test -e "$root/$path"; then
        printf 'Istnieje %s. Skrypt jest przeznaczony dla świeżej karty Zigbee.\n' "$path" >&2
        exit 1
    fi
done

# Pobiera przypiętą paczkę na laptopie i przygotowuje config bez haseł w argumentach.
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
python3 "$scripts/prepare-pi-smoke.py" "$work/runtime"
IFS= read -rs -p 'Silne hasło MQTT dla Zigbee2MQTT(min 16 znaków): ' password </dev/tty
printf '\n'
[[ ${#password} -ge 16 ]] || { printf 'Podaj co najmniej 16 znaków.\n' >&2; exit 1; }
printf 'zigbee2mqtt:%s\n' "$password" > "$work/passwd"
printf '%s' "$password" | python3 -c '
import json, sys
json.dump({
    "version": 5,
    "mqtt": {"server": "mqtt://127.0.0.1:1883", "user": "zigbee2mqtt",
             "password": sys.stdin.read()},
    "serial": {"port": sys.argv[1], "adapter": "ember", "baudrate": 115200, "rtscts": False},
    "advanced": {"network_key": "GENERATE", "pan_id": "GENERATE", "ext_pan_id": "GENERATE",
                 "log_output": ["console"]},
    "frontend": {"enabled": False}, "homeassistant": {"enabled": True},
}, sys.stdout)
' "$port" > "$work/configuration.yaml"
unset password
mosquitto_passwd -U "$work/passwd"
cat > "$work/mosquitto.conf" <<'CONF'
listener 1883 127.0.0.1
allow_anonymous false
password_file /etc/mosquitto/openroom.passwd
CONF

# Pobiera identyfikatory kont z obrazu i kopiuje konfigurację z ograniczonym dostępem.
uid_z2m="$(sudo awk -F: '$1=="zigbee2mqtt" {print $3}' "$root/etc/passwd")"
gid_z2m="$(sudo awk -F: '$1=="zigbee2mqtt" {print $3}' "$root/etc/group")"
uid_mqtt="$(sudo awk -F: '$1=="mosquitto" {print $3}' "$root/etc/passwd")"
gid_mqtt="$(sudo awk -F: '$1=="mosquitto" {print $3}' "$root/etc/group")"
[[ "$uid_z2m" =~ ^[0-9]+$ && "$gid_z2m" =~ ^[0-9]+$ && "$uid_mqtt" =~ ^[0-9]+$ && "$gid_mqtt" =~ ^[0-9]+$ ]]

# Tworzy /opt z prawem przejścia dla konta usługi mimo umask 077.
sudo install -d -m 0755 "$root/opt"
sudo install -d -m 0755 "$root/opt/zigbee2mqtt"
chmod -R a+rX "$work/runtime"
sudo cp -R --preserve=mode,timestamps "$work/runtime/." "$root/opt/zigbee2mqtt/"
sudo install -d -o "$uid_z2m" -g "$gid_z2m" -m 0700 "$root/var/lib/zigbee2mqtt"
sudo install -o "$uid_z2m" -g "$gid_z2m" -m 0600 "$work/configuration.yaml" "$root/var/lib/zigbee2mqtt/configuration.yaml"
sudo install -o "$uid_mqtt" -g "$gid_mqtt" -m 0600 "$work/passwd" "$root/etc/mosquitto/openroom.passwd"
sudo install -m 0644 "$work/mosquitto.conf" "$root/etc/mosquitto/mosquitto.conf"
sudo install -m 0644 "$scripts/zigbee2mqtt.service" "$root/etc/systemd/system/zigbee2mqtt.service"
# Karta dostaje definicję OpenRoom-ZB przed włączeniem usług.
bash "$converter_dir/install-converter.sh" "$root"
sudo systemctl --root="$root" enable mosquitto.service zigbee2mqtt.service
sudo touch "$root/etc/zigbee-router-provisioned"
sync
printf 'Zapisano Zigbee2MQTT i uwierzytelnianie MQTT. Broker nasłuchuje lokalnie na Pi.\n'
