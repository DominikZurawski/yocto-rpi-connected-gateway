FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
SRC_URI:append = " file://10-thread-router.conf file://60-thread-router.conf"

EXTRA_OECMAKE:append = " -DOTBR_SRP_SERVER_AUTO_ENABLE=ON"
RDEPENDS:${PN}:append = " bash iptables iptables-module-xt-set iptables-module-xt-pkttype \
    kernel-module-ip6-tables kernel-module-ip6table-filter kernel-module-xt-set \
    kernel-module-xt-pkttype kernel-module-ip-set-hash-net"

# Instaluje reguły z przypiętych źródeł OTBR. Systemd zastępuje otoczenie SysV.
do_install:append() {
    install -d "${D}${systemd_system_unitdir}/otbr-agent.service.d"
    install -m 0644 "${UNPACKDIR}/10-thread-router.conf" \
        "${D}${systemd_system_unitdir}/otbr-agent.service.d/10-thread-router.conf"
    install -d "${D}${sysconfdir}/sysctl.d" "${D}${libexecdir}"
    install -m 0644 "${UNPACKDIR}/60-thread-router.conf" \
        "${D}${sysconfdir}/sysctl.d/60-thread-router.conf"
    sed -e '/^\. \/lib\//d' -e 's/\<ip6tables\>/ip6tables-legacy/g' \
        -e 's/ipset list "\$1"/ipset list "$1" >\/dev\/null 2>\&1/' \
        "${S}/script/otbr-firewall" > "${D}${libexecdir}/thread-router-firewall"
    chmod 0755 "${D}${libexecdir}/thread-router-firewall"
    sed -i -e 's|@LIBEXECDIR@|${libexecdir}|g' \
        "${D}${systemd_system_unitdir}/otbr-agent.service.d/10-thread-router.conf"
}
