#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
    printf 'Użycie: bash %s UŻYTKOWNIK@PI\n' "$0" >&2
    exit 2
fi

pi="$1"
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d /tmp/openroom-z2m-local.XXXXXX)"
ssh_options=(-o StrictHostKeyChecking=yes -o UpdateHostKeys=no -o ConnectTimeout=8)
remote_dir=""

# Usuwa wyłącznie katalogi utworzone dla tej próby po stronie hosta i Pi.
cleanup()
{
    if [[ "$remote_dir" =~ ^/tmp/openroom-z2m\.[[:alnum:]]{6}$ ]]; then
        ssh "${ssh_options[@]}" -- "$pi" "rm -rf -- '$remote_dir'" </dev/null || true
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT

python3 "$script_dir/prepare-pi-smoke.py" "$work/runtime"
bytes="$(du -sb "$work/runtime" | cut -f1)"
available="$(ssh "${ssh_options[@]}" -- "$pi" "df -Pk /tmp | awk 'NR == 2 { print \$4 }'")"
printf 'Pliki próby: %s MiB. Wolne na /tmp Pi: %s MiB.\n' "$((bytes / 1048576))" "$((available / 1024))"
if (( bytes + 32 * 1048576 > available * 1024 )); then
    printf 'W /tmp Pi brakuje miejsca na paczkę z zapasem. Transfer pominięty.\n' >&2
    exit 1
fi

remote_dir="$(ssh "${ssh_options[@]}" -- "$pi" 'mktemp -d /tmp/openroom-z2m.XXXXXX')"
[[ "$remote_dir" =~ ^/tmp/openroom-z2m\.[[:alnum:]]{6}$ ]]
tar -C "$work/runtime" -czf - . | ssh "${ssh_options[@]}" -- "$pi" "tar -xzf - -C '$remote_dir'"

ssh "${ssh_options[@]}" -- "$pi" "sh -s -- '$remote_dir'" <<'PI'
set -eu
root="$1"
loader="$root/lib/ld-musl-aarch64.so.1"
node="$root/usr/bin/node"
libraries="$root/lib:$root/usr/lib"
data_dir="$root/test-data"
mkdir "$data_dir"

printf '\n== Pi i wersja Node.js ==\n'
uname -m
awk '/^(MemAvailable|SwapTotal):/' /proc/meminfo
"$loader" --library-path "$libraries" "$node" --version

# Ustawia nieistniejący port; Zigbee2MQTT nie uzyska dostępu do żadnego radia.
cat > "$data_dir/configuration.yaml" <<'YAML'
version: 5
mqtt:
  server: mqtt://127.0.0.1:1
serial:
  adapter: ember
  port: /dev/openroom-smoke-no-adapter
frontend:
  enabled: false
homeassistant:
  enabled: false
advanced:
  log_output: [console]
YAML

cat > "$root/measure.cjs" <<'JS'
process.on('exit', () => {
    console.log('Node peak RSS (KiB):', process.resourceUsage().maxRSS);
});
JS

printf '\n== Start Zigbee2MQTT bez adaptera ==\n'
cd "$root/app"
export ZIGBEE2MQTT_DATA="$data_dir"
export NODE_ENV=production
# Ogranicza czas próby na minimalnym Yocto bez polecenia timeout.
"$loader" --library-path "$libraries" "$node" \
    --require "$root/measure.cjs" index.js &
app_pid=$!
(
    sleep 45 &
    timer_pid=$!
    trap 'kill "$timer_pid" 2>/dev/null || :; exit 0' TERM
    wait "$timer_pid"
    kill -KILL "$app_pid" 2>/dev/null || :
) &
watchdog_pid=$!
result=0
wait "$app_pid" || result=$?
kill "$watchdog_pid" 2>/dev/null || :
wait "$watchdog_pid" 2>/dev/null || :
printf '\nKod zakończenia procesu: %s\n' "$result"
awk '/^(MemAvailable|SwapTotal):/' /proc/meminfo
PI
