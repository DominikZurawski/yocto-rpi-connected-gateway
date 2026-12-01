# Obraz routera nie potrzebuje pakietu testów ICU. W przypiętej wersji
# 78.3 linkowanie intltest kończy się błędem LL_message na aarch64.
# Ograniczamy obejście do testów tej wersji ICU na platformie docelowej.
DISTRO_FEATURES:remove:class-target = "ptest"
