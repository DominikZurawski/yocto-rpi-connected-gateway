FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

# Dołącz konfigurację sterownika mostka USB–UART na docelowej platformie.
SRC_URI:append:raspberrypi3-64 = " file://pmg24-usb-serial.cfg file://otbr-netfilter.cfg"
