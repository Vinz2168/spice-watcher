# SPICE Watcher

App per la barra dei menu di macOS: apre con Remote Viewer i file `.vv` di Proxmox appena arrivano in Download, ed elimina da Download i `pve-spice*.vv*` più vecchi di 20 secondi. Richiede un Mac Apple Silicon, `virt-viewer` installato con Homebrew e gli Xcode Command Line Tools.

Installa con `bash installa-spice-watcher.sh`, disinstalla con `bash installa-spice-watcher.sh --disinstalla`.
