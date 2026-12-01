require thread-router-image.bb

SUMMARY = "Obraz Raspberry Pi 3 z OpenThread Border Router"
IMAGE_INSTALL:append = " ot-br-posix kernel-module-tun sudo"

ROOTFS_POSTPROCESS_COMMAND += "thread_router_otbr_access "

# Daje kontu SSH dostęp do konsoli Thread i zachowuje odbiór RA w systemd-networkd.
thread_router_otbr_access() {
    install -d "${IMAGE_ROOTFS}${sysconfdir}/sudoers.d"
    printf '%s\n' 'developer ALL=(root) NOPASSWD: ${sbindir}/ot-ctl' \
        > "${IMAGE_ROOTFS}${sysconfdir}/sudoers.d/thread-router-otbr"
    chmod 0440 "${IMAGE_ROOTFS}${sysconfdir}/sudoers.d/thread-router-otbr"

    install -d "${IMAGE_ROOTFS}${sysconfdir}/systemd/network/10-stage2-wifi.network.d"
    printf '%s\n' '[Network]' 'IPv6AcceptRA=yes' \
        > "${IMAGE_ROOTFS}${sysconfdir}/systemd/network/10-stage2-wifi.network.d/60-otbr.conf"
}
