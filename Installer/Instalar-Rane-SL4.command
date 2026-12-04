#!/bin/bash
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
PKG="$DIR/RaneSL4-macOS-Universal.pkg"

# >>> ui-lang: copied verbatim into every end-user script; tools/check-package.sh compares each copy with
# tools/ui-lang.sh. UI_LANG is the first of the user's preferred languages (System Settings > General >
# Language & Region) that the installer has pages in: es for Spanish (es, es-ES, es-419...), en for English,
# and en if neither is in the list. Installer.app chooses the package's pages the same way, so the scripts
# and the installer always agree (docs/LOCALISATION.md, section 1).
# msg EN ES prints the message in that language, with a newline.
ui_lang() {
    local lang
    # defaults prints the list as "(", then one entry a line ('    "es-419",'), then ")": the entries in order.
    while read -r lang; do
        lang=${lang//[\",]/}
        case "$lang" in
            es | es-* | es_*) echo es; return ;;
            en | en-* | en_*) echo en; return ;;
        esac
    done < <(defaults read -g AppleLanguages 2>/dev/null | sed '1d;$d')
    echo en
}
UI_LANG=$(ui_lang)
msg() {
    if [ "$UI_LANG" = es ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi
}
# <<< ui-lang

clear
echo "=========================================================="
msg "   RANE SL4 DRIVER INSTALLER (Apple Silicon M1/M2/M3/M4)  " \
    "   INSTALADOR DRIVER RANE SL4 (Apple Silicon M1/M2/M3/M4) "
msg "   Original idea and project by: pepelee (PPLEE)          " \
    "   Idea original y proyecto por: pepelee (PPLEE)          "
msg "   Instagram: https://www.instagram.com/pepeleedj/        " \
    "   Instagram: https://www.instagram.com/pepeleedj/        "
echo "=========================================================="
echo ""

if [ ! -f "$PKG" ]; then
    msg "Error: $PKG isn't in this folder." \
        "Error: No se encuentra $PKG en esta carpeta."
    read -p "$(msg "Press ENTER to quit..." "Pulsa ENTER para salir...")"
    exit 1
fi

msg "Removing macOS's quarantine block (Gatekeeper)..." \
    "Eliminando bloqueo de cuarentena de macOS (Gatekeeper)..."
xattr -cr "$DIR" 2>/dev/null || true

msg "Installing the Rane SL4 CoreAudio driver, SL4Api (Serato DJ) and the Control Panel..." \
    "Instalando Rane SL4 CoreAudio Driver, SL4Api (Serato DJ) y Panel de Control..."
msg "(It will ask for your Mac's login password)" \
    "(Te pedirá la contraseña de inicio de sesión de tu Mac)"
echo ""
sudo installer -pkg "$PKG" -target /

echo ""
echo "=========================================================="
msg "   INSTALLATION COMPLETE — by pepelee                     " \
    "   INSTALACIÓN COMPLETADA CON ÉXITO — by pepelee          "
msg "   Instagram: @pepeleedj (instagram.com/pepeleedj/)       " \
    "   Instagram: @pepeleedj (instagram.com/pepeleedj/)       "
echo "=========================================================="
msg " - CoreAudio driver: /Library/Audio/Plug-Ins/HAL/SL4Device.driver" \
    " - Driver CoreAudio: /Library/Audio/Plug-Ins/HAL/SL4Device.driver"
msg " - Serato DJ (2.5.5) library: /Library/Frameworks/SL4Api.framework" \
    " - Librería Serato DJ (2.5.5): /Library/Frameworks/SL4Api.framework"
msg " - Control app: /Applications/SL 4 Control Panel.app" \
    " - App de control: /Applications/SL 4 Control Panel.app"
msg " - Terminal tools: /usr/local/bin/sl4panel, sl4dump, sl4flash" \
    " - Utilidades CLI: /usr/local/bin/sl4panel, sl4dump, sl4flash"
msg " - The audio engine (coreaudiod) was restarted." \
    " - Motor de audio (coreaudiod) recargado."
msg " - No need to restart the Mac." \
    " - No es necesario reiniciar el Mac."
echo ""
read -p "$(msg "Press ENTER to close this window..." "Pulsa ENTER para cerrar esta ventana...")"
