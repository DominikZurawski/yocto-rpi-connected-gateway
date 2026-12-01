require recipes-core/images/core-image-minimal.bb

SUMMARY = "Minimalny obraz Raspberry Pi 3 z Wi-Fi i SSH"

IMAGE_FEATURES:append = " ssh-server-openssh"
IMAGE_INSTALL:append = " wpa-supplicant systemd-networkd kernel-module-brcmfmac kernel-module-brcmfmac-cyw linux-firmware-bcm43430 wireless-regdb-static kernel-module-cp210x"

inherit extrausers thread-router-wifi-ssh
EXTRA_USERS_PARAMS = "useradd -m -p '*' -s /bin/sh -G systemd-journal developer;"
