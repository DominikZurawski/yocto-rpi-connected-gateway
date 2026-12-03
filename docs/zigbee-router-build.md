# Obraz Zigbee na Raspberry Pi 3

`zigbee-router-image` dziedziczy Wi-Fi, SSH i moduł CP210x z `thread-router-image`.
Dodaje Mosquitto oraz konto Zigbee2MQTT z dostępem do portów `dialout`. Start
Mosquitto wymaga znacznika `/etc/zigbee-router-provisioned`, który skrypt
tworzy na końcu przygotowania karty. Obraz nie zawiera OTBR.

Na pierwszą próbę instalujemy Zigbee2MQTT 2.14.4 przy przygotowaniu karty. Skrypt
używa tej samej przypiętej paczki ARM64, która wystartowała na Pi w próbie bez
adaptora. Dostarcza ona Node.js i biblioteki musl. Usługa systemd uruchamia
paczkę bez kontenera. Zestaw nie używa pakietu Node.js z Yocto.

## Build na Ubuntu

Użyj istniejącego katalogu roboczego z warstwami skonfigurowanymi według
[instrukcji Thread](thread-router-build.md).

```bash
(
  set -e
  source "$HOME/yocto/rpi-sentinel-wrynose/layers/openembedded-core/oe-init-build-env" \
         "$HOME/yocto/build-thread-router"
  bitbake-getvar -q -r zigbee-router-image --value IMAGE_INSTALL
  bitbake -R conf/thread-router-cache.conf zigbee-router-image
  deploy_dir=$(bitbake-getvar -q -r zigbee-router-image --value DEPLOY_DIR_IMAGE)
  grep -E '^(mosquitto|kernel-module-cp210x)[[:space:]-]' \
    "$deploy_dir/zigbee-router-image-raspberrypi3-64.rootfs.manifest"
  readlink -f "$deploy_dir/zigbee-router-image-raspberrypi3-64.rootfs.wic.bz2"
)
```

Odczyt zmiennej pokazuje deklarowane pakiety, BitBake buduje obraz, a manifest i
`readlink` pozwalają sprawdzić zawartość i wskazać wynikowy plik. Przed zapisem
jedynej karty uzgodnij sposób zachowania działającego stanowiska Thread.

## Zapis karty z Wi-Fi, SSH i Zigbee

Uruchom jeden blok z [instrukcji zapisu karty](thread-router-build.md#zapis-dowolnej-wersji-obrazu-i-konfiguracja-sieci).
Przy obrazie Zigbee blok sprawdza narzędzie i profil aliasu PMG24 przed zapisem,
a potem w tym samym przebiegu konfiguruje Wi-Fi, SSH i Zigbee oraz
instaluje konwerter z sąsiedniego repozytorium OpenRoomNode. W trakcie poprosi
o hasło MQTT. Gotowość karty potwierdzają komunikaty zapisu wszystkich konfiguracji.
Broker po świeżym zapisie nasłuchuje lokalnie. Certyfikat i konfiguracja TLS
dla HA wymagają osobnego odtworzenia.

### Dokończenie na karcie zapisanej wcześniej

Po zapisie obrazu i konfiguracji Wi-Fi/SSH zamontuj partycję root świeżego
obrazu Zigbee. Na Ubuntu sprawdź obecność `mosquitto_passwd` (pakiet
`mosquitto`) i Python 3 z obsługą filtrów archiwum tar. Wywołaj z repozytorium
Yocto, podstawiając punkt montowania i alias odczytany na Pi:

```bash
bash scripts/zigbee/provision-card.sh /ŚCIEŻKA/MONTOWANIA/ROOT /dev/serial/by-id/usb-SONOFF_…
```

Skrypt pobiera paczkę, weryfikuje sumy i prosi o hasło MQTT. Hasło jest zapisane
z ograniczonym dostępem w konfiguracji klienta i jako skrót w pliku brokera.
Mosquitto nasłuchuje tylko na `127.0.0.1:1883`. Integrację po sieci z HA
skonfigurujemy po sprawdzeniu koordynatora.

Po starcie Pi z podłączonym PMG24 sprawdź przez SSH:

```sh
systemctl is-active mosquitto.service zigbee2mqtt.service
journalctl -b -u zigbee2mqtt.service -n 80 --no-pager
```

Oczekujemy dwóch stanów `active` oraz odczytu wersji koordynatora i potwierdzenia
połączenia MQTT w logu. Wklej tylko linie potwierdzające te wyniki lub odpowiedni
błąd, bez danych sieciowych.
