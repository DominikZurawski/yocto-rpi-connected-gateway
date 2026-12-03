# Yocto Raspberry Pi Thread Border Router

Obraz Yocto 6.0.4 Wrynose dla Raspberry Pi 3 Model B w projekcie OpenRoom Node. Platforma budowania to `raspberrypi3-64`, a usługi uruchamia systemd. Pi korzysta z domowego Wi-Fi i SSH. Do próby Thread używamy adaptera SONOFF Dongle-PMG24 jako koprocesora radiowego.

| Wariant | Zawartość |
| --- | --- |
| `thread-router-image` | Obraz bazowy z Wi-Fi, SSH i modułem USB–UART CP210x. |
| `thread-router-otbr-image` | Obraz bazowy rozszerzony o OpenThread Border Router. |

- [Budowanie, przygotowanie karty i próba Spinel](docs/thread-router-build.md)
- [Przypięte źródła i warstwy](build-config/sources.lock)

Skrypty w `scripts/` służą do zapisu obrazu na microSD, konfiguracji Wi-Fi i klucza publicznego SSH oraz lokalnego odczytu diagnostyki Wi-Fi z karty. Dane Wi-Fi, prywatne klucze i Thread Operational Dataset przechowuj poza Git.

Punkt wyjścia to [yocto-rpi-health-monitor](https://github.com/DominikZurawski/yocto-rpi-health-monitor) w rewizji `40796f0853a416396401bdcf6dd90b9f0d932c70`.

## Tymczasowa próba Zigbee2MQTT

Z katalogu głównego repozytorium Yocto uruchom na Ubuntu polecenie poniżej i podstaw własny adres SSH Raspberry Pi.

```bash
bash scripts/zigbee/pi-smoke.sh developer@ADRES_PI
```

Skrypt pobiera oficjalne pliki Zigbee2MQTT dla ARM64 i uruchamia je w katalogu tymczasowym na bieżącym obrazie Pi. Używa celowo nieistniejącego portu szeregowego. Pozwala sprawdzić start aplikacji i pamięć procesu, zachowując konfigurację Yocto i firmware adaptera.
