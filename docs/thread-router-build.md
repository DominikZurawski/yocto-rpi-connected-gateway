# Obraz bazowy Thread Router na Raspberry Pi 3

Na tym kroku przygotowujemy minimalny Linux z systemd, Wi-Fi i SSH. Wariant `thread-router-image` pochodzi z `core-image-minimal`. Włącza własną warstwę i korzysta z pakietów oraz konfiguracji sieci sprawdzonych w projekcie bazowym. Przed dodaniem OpenThread Border Router (OTBR) zweryfikuj metadane i listę pakietów.

## Próba metadanych na Ubuntu

Wklej całość do Bash uruchomionego w katalogu głównym tego repozytorium lub w jego podkatalogu. Blok korzysta z przypiętych źródeł używanych przez rpi-sentinel. Tworzy osobny katalog roboczy na ext4 w katalogu domowym. Nigdy nie uruchamia budowania obrazu ani zapisu karty microSD.

```bash
(
    set -e -o pipefail
    project=$(git rev-parse --show-toplevel)
    layers="$HOME/yocto/rpi-sentinel-wrynose/layers"
    build_dir="$HOME/yocto/build-thread-router"

    while read -r name revision; do
        git -C "$layers/$name" diff --quiet HEAD --
        test "$(git -C "$layers/$name" rev-parse HEAD)" = "$revision"
        printf 'Przypięta warstwa: %s\n' "$name"
    done < <(awk -F ' *[|] *' '$1 !~ /^#/ && NF == 4 {print $1, $3}' \
        "$project/build-config/sources.lock")

    source "$layers/openembedded-core/oe-init-build-env" "$build_dir"
    install -m 0644 "$project/build-config/thread-router.conf" conf/thread-router.conf
    if ! grep -Fxq 'require conf/thread-router.conf' conf/local.conf; then
        printf '\nrequire conf/thread-router.conf\n' >> conf/local.conf
    fi
    for layer in "$layers/meta-yocto/meta-poky" "$layers/meta-raspberrypi" \
        "$layers/meta-openembedded/meta-oe" "$layers/meta-openembedded/meta-python" \
        "$layers/meta-openembedded/meta-networking" "$project/meta-thread-router"; do
        if ! grep -Fq -- "$layer" conf/bblayers.conf; then
            bitbake-layers add-layer "$layer"
        fi
    done

    bitbake --version
    bitbake-layers show-layers
    bitbake -p
    for var in MACHINE INIT_MANAGER IMAGE_FEATURES IMAGE_INSTALL; do
        printf '\n== %s ==\n' "$var"
        bitbake-getvar -r thread-router-image --value "$var"
    done
)
```

- `git` i `awk` porównują rewizje lokalnych źródeł z listą przypięć. Rozbieżność zatrzymuje próbę.
- `source` ładuje środowisko Yocto i przygotowuje osobny katalog roboczy. `install` kopiuje profil, a `bitbake-layers` dopisuje i pokazuje używane warstwy.
- `bitbake -p` sprawdza, czy BitBake potrafi odczytać metadane przepisów. `bitbake-getvar` pokazuje rozwinięte ustawienia tylko dla docelowego obrazu.

Kryterium zaliczenia to BitBake 2.18.0, obecność `thread-router` wśród warstw, poprawne odczytanie metadanych, `raspberrypi3-64`, `systemd`, funkcja `ssh-server-openssh` oraz pakiety `wpa-supplicant` i `systemd-networkd`. `IMAGE_INSTALL` powinno być wolne od pakietów monitoringu i uprawnień ćwiczeniowych. Dopiero późniejszy manifest zbudowanego obrazu potwierdzi finalny zestaw pakietów, a uruchomienie Pi sprawdzi sieć.

Profil Wi-Fi/SSH zachowuje ścieżki wymagane przez odziedziczony skrypt `scripts/provision-wifi-card.sh`, w tym katalog `/etc/rpi-health-monitor` na karcie. Jest to interfejs konfiguracyjny skryptu. Plik Wi-Fi i klucz publiczny dostarcza się na kartę lokalnie. Prywatne klucze i dane dostępowe pozostają poza repozytorium.

[Yocto 6.0.4 — dokumentacja](https://docs.yoctoproject.org/6.0.4/ref-manual/index.html)

## Sterownik portu USB PMG24

PMG24 wykryty na USB jako `10c4:ea60` potrzebuje sterownika jądra Linux `cp210x`, aby utworzyć port szeregowy. Poprawka receptury jądra 6.18 dołącza fragment konfiguracji budujący moduł. Receptura obrazu instaluje jego pakiet `kernel-module-cp210x`. Firmware wbudowanego Wi-Fi ograniczamy do BCM43430 dla potwierdzonego Raspberry Pi 3 Model B.

W nowym terminalu Bash na Ubuntu aktywuj środowisko istniejącego katalogu roboczego i wykonaj próbę:

```bash
source "$HOME/yocto/rpi-sentinel-wrynose/layers/openembedded-core/oe-init-build-env" "$HOME/yocto/build-thread-router"
bitbake --version
bitbake-layers show-appends | grep -E 'linux-raspberrypi_6[.]18|meta-thread-router'
bitbake-getvar -r thread-router-image --value IMAGE_INSTALL
```

`source` ładuje skrypt w obecnym terminalu. Dodaje narzędzia do `PATH` i przechodzi do katalogu roboczego. `bitbake --version` potwierdza aktywną wersję. `show-appends` pokazuje powiązanie poprawki z recepturą jądra, a `bitbake-getvar` deklarowane pakiety obrazu. Kryterium to widoczna poprawka z `meta-thread-router` i pakiet `kernel-module-cp210x`, przy zachowaniu `linux-firmware-bcm43430`.

Przed pełnym buildem sprawdź wolne miejsce w katalogu roboczym i możliwość ponownego użycia pamięci budowania. Po zbudowaniu obrazu sprawdź moduł w manifeście i na uruchomionym Pi wykonaj `modinfo -F filename cp210x`, sprawdź przypisanie sterownika do interfejsu USB oraz port `/dev/ttyUSB*` i alias `by-id`. Zaliczenie portu wymaga odczytu na sprzęcie.

## Zapis dowolnej wersji obrazu i konfiguracja sieci

1. W **Dyskach** zidentyfikuj czytnik po pojemności i partycjach, porównując stan przed włożeniem karty i po nim. Jeśli karta zawiera działający system, zrób pełną kopię przez **Utwórz obraz dysku** i przechowuj ją lokalnie. Dane Wi-Fi mogą być w kopii. Sprawdź identyfikację przez `lsblk -e 7 -o PATH,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS`.
2. Wybierz konkretny plik `.wic.bz2` z katalogu wdrożeniowego danego buildu. Do odtwarzalnych prób używaj rzeczywistego pliku z datą w nazwie. Symlink bez daty wskazuje najnowszy build. Poniższy skrypt współpracuje z profilem Wi-Fi/SSH z tego projektu i oczekuje po zapisie partycji ext4 z etykietą `root` oraz znacznika obrazu na partycji.
3. W katalogu repozytorium sprawdź, czy istnieje profil `.local/wifi-default` (SSID i hasło w osobnych wierszach) oraz klucz publiczny `~/.ssh/id_ed25519.pub`. Dla obrazu OTBR wykonaj najpierw [Karta i konfiguracja agenta](#karta-i-konfiguracja-agenta). Profil zapisujesz w `.local/otbr-rcp-port` w repozytorium, a blok sam kopiuje go do katalogu roboczego.

```bash
(
  set -e
  read -r -e -p 'Ścieżka obrazu .wic.bz2: ' image
  image=$(realpath -e -- "$image")
  key="$HOME/.ssh/id_ed25519.pub"
  if [[ ! -s "$key" || ! -s .local/wifi-default ]]; then
    printf 'Sprawdź pliki ~/.ssh/id_ed25519.pub i .local/wifi-default. Karta nie została zapisana.\n' >&2
    exit 1
  fi
  if [[ ${image##*/} == thread-router-otbr-image*.wic.bz2 ]]; then
    bash scripts/provision-otbr-card.sh --check
  fi
  if [[ ${image##*/} == zigbee-router-image*.wic.bz2 ]]; then
    converter_dir="$(realpath -e -- ../../ESP32/OpenRoomNode/tools/zigbee)"
    for file in install-converter.sh openroom-zb.mjs 20-openroom-converter.conf; do
      test -s "$converter_dir/$file"
    done
    command -v mosquitto_passwd >/dev/null || {
      printf 'Brakuje mosquitto_passwd. Karta nie została zapisana.\n' >&2
      exit 1
    }
    bash scripts/provision-otbr-card.sh --check
  fi
  work=$(mktemp -d "$HOME/yocto/card-setup.XXXXXX")
  trap 'rm -rf -- "$work"' EXIT
  mkdir -m 700 "$work/.local" "$work/scripts"
  install -m 600 .local/wifi-default "$work/.local/wifi-default"
  if [[ -f .local/otbr-rcp-port ]]; then
    install -m 600 .local/otbr-rcp-port "$work/.local/otbr-rcp-port"
  fi
  cp scripts/{remove-deploy-card,provision-wifi-card,provision-otbr-card}.sh "$work/scripts/"
  if [[ ${image##*/} == zigbee-router-image*.wic.bz2 ]]; then
    mkdir "$work/scripts/zigbee"
    cp scripts/zigbee/{prepare-pi-smoke.py,provision-card.sh,zigbee2mqtt.service} "$work/scripts/zigbee/"
    cp "$converter_dir"/{install-converter.sh,openroom-zb.mjs,20-openroom-converter.conf} "$work/scripts/zigbee/"
  fi
  lsblk -e 7 -o PATH,SIZE,MODEL,TRAN,TYPE,FSTYPE,LABEL,MOUNTPOINTS
  read -r -p 'Ścieżka całej karty potwierdzona w lsblk: ' card
  sha=$(sha256sum -- "$image" | cut -d ' ' -f 1)
  bash "$work/scripts/remove-deploy-card.sh" "$card" "$image" "$sha" "$key"
)
```

Skrypt zapisu obsługuje sprawdzony czytnik USB rozpoznawany jako `Storage Device`. Przy innym czytniku użyj narzędzia **Dyski** do zapisu obrazu, a po zapisie odmontuj partycję `root` i wykonaj `bash "$work/scripts/provision-wifi-card.sh" --saved PARTYCJA KLUCZ.pub` w tym samym bloku, w miejsce wywołania skryptu zapisu. Suma liczy się z wybranego pliku i sprawdza jego spójność między wyborem a zapisem.

Po wybraniu karty skrypt prosi o potwierdzenie `NADPISZ /dev/...`. Komunikat `Zapis obrazu zakończony.` potwierdza zakończenie zapisu obrazu. Następnie pojawi się `Konfiguracja Wi-Fi i SSH zapisana na karcie.`. Dla wariantu OTBR zobaczysz też `Konfiguracja OTBR zapisana na karcie.`. Końcowe `Karta jest gotowa do uruchomienia Raspberry Pi.` potwierdza także zapis konfiguracji Wi-Fi i klucza publicznego SSH oraz odmontowanie partycji. Działanie sieci i radia sprawdzisz po starcie Pi.

Jeśli skrypt kończy się komunikatem `Zapisz jeden pełny alias /dev/serial/by-id/...` przed potwierdzeniem nadpisania, zapis karty się nie rozpoczął. Uzupełnij profil w repozytorium według kroku 3 i uruchom blok od początku.

Kryterium po starcie: Pi jest osiągalne przez SSH po Wi-Fi, a podłączony PMG24 daje port `ttyUSB*` ze sterownikiem `cp210x`.


## Próba receptury OTBR

Wykonaj ponownie blok z sekcji [Próba metadanych na Ubuntu](#próba-metadanych-na-ubuntu). Dodaje on trzy przypięte warstwy z `meta-openembedded`. Następnie odczytaj dostawcę i przypięcie źródeł receptury. Pierwszy blok używa podpowłoki, dlatego aktywuj środowisko ponownie:

```bash
source "$HOME/yocto/rpi-sentinel-wrynose/layers/openembedded-core/oe-init-build-env" \
       "$HOME/yocto/build-thread-router" &&
bitbake-layers show-recipes ot-br-posix &&
bitbake-getvar -q -r ot-br-posix --value SRCREV
```

`show-recipes` wskazuje dostawcę receptury, a odczyt `SRCREV` zwraca commit źródeł OTBR. Kryterium: poprawne parsowanie, dostawca `meta-networking` i rewizja `0700948634b85947e893a65e3d510ed870a5755b`. Odczyty metadanych nie uruchamiają kompilacji.

Sprawdzona receptura rejestruje `otbr-agent.service`, korzysta z Avahi do mDNS i domyślnie ustawia `eth0`. Usługa czyta `/etc/default/otbr-agent`. W następnej porcji skonfigurujemy dla Pi `wlan0`, interfejs Thread `wpan0` i adres portu RCP z parametrami 115200 baud bez sprzętowej kontroli przepływu. Pełny alias portu zostanie podany na konkretnym Pi. Obraz bazowy w tej porcji służy wyłącznie do potwierdzenia warstw i receptury.

## Build obrazu OTBR i próba Spinel

Na obecnym Pi zapisz lokalnie pełny alias portu PMG24, który rozwiązuje się do `/dev/ttyUSB0`. Możesz odczytać go przez `ls -l /dev/serial/by-id/`. Alias potrzebny jest później przy przygotowaniu karty. Nie udostępniaj numeru seryjnego.

### Build na Ubuntu

```bash
(
  set -e
  source "$HOME/yocto/rpi-sentinel-wrynose/layers/openembedded-core/oe-init-build-env" \
         "$HOME/yocto/build-thread-router"
  cache="$HOME/yocto/rpi-sentinel-wrynose"
  printf 'DL_DIR = "%s/downloads"\nSSTATE_DIR = "%s/sstate-cache"\n' \
    "$cache" "$cache" > conf/thread-router-cache.conf
  bitbake -R conf/thread-router-cache.conf thread-router-otbr-image
  deploy_dir=$(bitbake-getvar -q -r thread-router-otbr-image --value DEPLOY_DIR_IMAGE)
  grep -E '^(ot-br-posix|sudo|iptables|kernel-module-(cp210x|tun|ip-set-hash-net|ip6-tables|ip6table-filter))(-|[[:space:]]|$)' \
    "$deploy_dir/thread-router-otbr-image-raspberrypi3-64.rootfs.manifest"
  readlink -f "$deploy_dir/thread-router-otbr-image-raspberrypi3-64.rootfs.wic.bz2"
)
```

Skrypt środowiska wybiera istniejący katalog roboczy. BitBake buduje nowy wariant z użyciem cache. Manifest ma pokazać OTBR, CP210x i TUN. TUN pozwala agentowi udostępnić w jądrze wirtualny interfejs IP `wpan0`. Ostatnie polecenie wskazuje obraz z datą w nazwie do zapisu na kartę.

## Połączenie SSH po uruchomieniu nowej karty

1. Uruchom Pi z nowej karty, z podłączonym PMG24. Połącz laptop z tą samą siecią domową. Na Ubuntu sprawdź swój adres Wi-Fi i długość prefiksu:

```bash
  ip a
  read -r -p 'Sieć domowa z prefiksem, np. 192.168.1.0/24: ' lan
  nmap -p 22 --open "$lan"
```

2. Po potwierdzeniu adresu Pi usuń stary zapis klucza hosta dla tego adresu. Po ponownym zapisaniu karty nowy obraz może wygenerować własny klucz hosta.

```bash
  read -r -p 'Adres IPv4 Raspberry Pi: ' pi
  ssh-keygen -R "$pi"
```

3. Zaloguj się jako `developer` znanym kluczem z instrukcji projektu bazowego. Przy przygotowaniu karty jego część publiczna to `$HOME/.ssh/id_ed25519.pub`.

```bash
  ssh -i "$HOME/.ssh/id_ed25519" "developer@$pi"
```

### Karta i konfiguracja agenta

Przed pierwszym zapisem obrazu OTBR zapisz pełny alias PMG24, odczytany na Pi przez `ls -l /dev/serial/by-id/`. W katalogu repozytorium Yocto wklej:

```bash
read -r -p 'Pełny alias /dev/serial/by-id/... odczytany na Pi: ' rcp
if [[ "$rcp" =~ ^/dev/serial/by-id/[A-Za-z0-9._:+-]+$ ]]; then
    mkdir -p .local
    (umask 077; printf '%s\n' "$rcp" > .local/otbr-rcp-port)
    bash scripts/provision-otbr-card.sh --check
else
    echo 'Podaj pełny alias by-id, bez części po strzałce.'
fi
unset rcp
```

`read` pobiera alias bez wpisywania go w historię poleceń, a `--check` sprawdza poprawność profilu bez wyświetlania aliasu. Profil pozostaje lokalny w ignorowanym `.local`. Użyj [uniwersalnego bloku zapisu karty](#zapis-dowolnej-wersji-obrazu-i-konfiguracja-sieci), wskazując plik `thread-router-otbr-image*.wic.bz2`. Przy standardowej nazwie obrazu skrypt sprawdza profil OTBR przed nadpisaniem karty. Po zapisie skrypt provisioningu wykrywa nakładkę OTBR na zamontowanej partycji i zapisuje `/etc/thread-router/otbr.env` przy tym samym montowaniu co Wi-Fi i SSH. Dla obrazu bazowego bez nakładki pomija konfigurację OTBR.

Kryterium przygotowania karty to komunikaty `Konfiguracja OTBR zapisana na karcie.` i `Karta jest gotowa do uruchomienia Raspberry Pi.`. Ręczne montowanie partycji po tym kroku jest zbędne. Agent użyje `wlan0`, `wpan0` i portu RCP przy 115200 baud. Dataset Thread skonfigurujemy po próbie Spinel.

### Próba po starcie Pi

Odmontuj kartę w **Dyskach** i uruchom z niej Pi z podłączonym PMG24. Po zalogowaniu przez SSH wykonaj:

```sh
systemctl is-active otbr-agent.service
sudo -n ot-ctl rcp version
sudo -n ot-ctl state
```

Pierwszy odczyt sprawdza usługę, drugi pobiera wersję radia przez Spinel, a trzeci odczytuje stan stosu Thread. Kryterium pierwszej próby to `active` i wersja radia zakończona `Done`. Przed konfiguracją sieci oczekujemy stanu `disabled`. Przy problemie podeślij błąd z powyższych poleceń i ostatnie wpisy z `journalctl -u otbr-agent.service -b -n 40 --no-pager` po pominięciu numeru seryjnego adaptera. Jeśli `ot-ctl` odmówi dostępu, zanotuj to jako problem uprawnień do lokalnego gniazda usługi.

[OpenThread — próba RCP i CLI](https://openthread.io/codelabs/openthread-hardware)

### Kontrola obrazu pod Thread i Matter

Po uruchomieniu nowego wariantu sprawdź przez SSH:

```sh
systemctl is-active otbr-agent.service avahi-daemon.service
sudo -n /usr/sbin/ot-ctl rcp version
sudo -n /usr/sbin/ot-ctl srp server state
cat /proc/sys/net/ipv6/conf/all/forwarding
ip -6 addr show dev wlan0
ip -6 route show
ss -lnt 'sport = :8081'
```

Oczekujemy aktywnych usług, odczytu wersji zakończonego `Done`, wartości `1` dla forwardingu i nasłuchu REST na adresie lokalnym Pi. Stan SRP sprawdź ponownie po utworzeniu sieci Thread. Z drugiego hosta sprawdź ogłoszenie `_meshcop._udp` i po dołączeniu C6 sprawdź ping IPv6 do jego adresu z prefiksu OMR. Przy błędzie startu odczytaj dziennik agenta. Pomiń identyfikator adaptera i dane sieci Thread w przekazywanych wynikach.

Dla osobnego hosta Home Assistant z klientem OpenSSH API można udostępnić przez tunel, pozostawiając port 8081 OTBR na loopback Pi. Uruchom na hoście, który udostępnia tunel procesowi Home Assistant:

```bash
read -r -p 'Adres Raspberry Pi: ' pi
ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:8081:127.0.0.1:8081 "developer@$pi"
```

W integracji OTBR użyj `http://127.0.0.1:8081`, jeśli proces Home Assistant współdzieli sieć z klientem SSH. Instalacja izolowana, w tym Home Assistant OS lub kontener z osobną przestrzenią sieciową, wymaga sposobu dostępu dopasowanego do wybranego wdrożenia. Tunel obsługuje API zarządzania, a ruch Matter i wykrywanie usług wymagają działającej sieci IPv6 i multicastu pomiędzy urządzeniami.
