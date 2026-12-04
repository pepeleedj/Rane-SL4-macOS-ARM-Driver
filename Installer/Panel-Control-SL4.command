#!/bin/bash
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
msg "   RANE SL4 CONTROL PANEL — by pepelee (@pepeleedj)       " \
    "   PANEL DE CONTROL RANE SL4 — by pepelee (@pepeleedj)    "
msg "   Instagram: https://www.instagram.com/pepeleedj/        " \
    "   Instagram: https://www.instagram.com/pepeleedj/        "
echo "=========================================================="
echo ""
# The SL 4 Control Panel app if it is installed; if not, the status in Terminal.
if [ -d "/Applications/SL 4 Control Panel.app" ]; then
    open "/Applications/SL 4 Control Panel.app"
    exit 0
elif [ -x "/usr/local/bin/sl4panel" ]; then
    /usr/local/bin/sl4panel status
else
    msg "The sl4panel tool isn't installed yet at /usr/local/bin/sl4panel." \
        "La herramienta sl4panel aún no está instalada en /usr/local/bin/sl4panel."
    msg "Run Instalar-Rane-SL4.command (install) or RaneSL4-macOS-Universal.pkg first." \
        "Ejecuta primero Instalar-Rane-SL4.command o RaneSL4-macOS-Universal.pkg"
fi
echo ""
read -p "$(msg "Press ENTER to close this window..." "Pulsa ENTER para cerrar esta ventana...")"
