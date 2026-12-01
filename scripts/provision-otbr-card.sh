#!/usr/bin/env bash
set -euo pipefail

profile="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/.local/otbr-rcp-port"

# Odczytuje jeden alias bez interpretowania zawartości jako kodu powłoki.
read_port() {
    local -a lines
    if [[ -r "$profile" ]]; then
        mapfile -t lines < "$profile"
        if [[ ${#lines[@]} -eq 1 && "${lines[0]}" =~ ^/dev/serial/by-id/[A-Za-z0-9._:+-]+$ ]]; then
            printf '%s\n' "${lines[0]}"
            return 0
        fi
    fi
    printf 'Zapisz jeden pełny alias /dev/serial/by-id/... w %s.\n' "$profile" >&2
    return 1
}

if [[ $# -ne 1 ]]; then
    printf 'Użycie: %s --check | ZAMONTOWANA_PARTYCJA_ROOT\n' "$0" >&2
    exit 2
fi
if [[ "$1" == --check ]]; then
    read_port >/dev/null
    exit
fi

root="$(realpath -e -- "$1")"
if [[ "$root" == / ]] || ! mountpoint -q -- "$root" ||
   ! sudo test -f "$root/etc/rpi-health-monitor/stage2-wifi-image"; then
    printf 'Wskaż zamontowaną partycję root obrazu routera.\n' >&2
    exit 1
fi

dropin='systemd/system/otbr-agent.service.d/10-thread-router.conf'
if ! sudo test -f "$root/usr/lib/$dropin" && ! sudo test -f "$root/lib/$dropin"; then
    exit 0
fi

rcp="$(read_port)"
config="$(mktemp)"
trap 'rm -f -- "$config"' EXIT
printf 'OTBR_AGENT_OPTS="-I wpan0 -B wlan0 spinel+hdlc+uart://%s?uart-baudrate=115200"\nOTBR_NO_AUTO_ATTACH=1\n' \
    "$rcp" > "$config"
sudo install -D -o root -g root -m 0644 "$config" "$root/etc/thread-router/otbr.env"
printf 'Konfiguracja OTBR zapisana na karcie.\n'
