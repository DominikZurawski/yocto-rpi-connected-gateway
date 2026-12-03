require thread-router-image.bb

SUMMARY = "Baza bramki Zigbee dla Raspberry Pi 3 z Wi-Fi i SSH"

# Zigbee2MQTT korzysta z Node.js dostarczonego w przypiętej paczce ARM64.
IMAGE_INSTALL:append = " mosquitto"
# Paczka ARM64 zajmuje około 130 MiB, a dane sieci zostają na karcie.
IMAGE_ROOTFS_EXTRA_SPACE:append = " + 262144"
EXTRA_USERS_PARAMS:append = " groupadd -r zigbee2mqtt; useradd -r -M -g zigbee2mqtt -G dialout -s /bin/false zigbee2mqtt;"

ROOTFS_POSTPROCESS_COMMAND += "zigbee_router_gate_mosquitto "

# Jednostka pozostaje dostępna dla presetów Yocto. Start wymaga ukończonego provisioningu.
zigbee_router_gate_mosquitto() {
    dropin="${IMAGE_ROOTFS}${sysconfdir}/systemd/system/mosquitto.service.d"
    install -d "$dropin"
    printf '%s\n' '[Unit]' 'ConditionPathExists=/etc/zigbee-router-provisioned' \
        > "$dropin/10-zigbee-router-provisioning.conf"
    touch "${IMAGE_ROOTFS}${sysconfdir}/zigbee-router-image"
}
