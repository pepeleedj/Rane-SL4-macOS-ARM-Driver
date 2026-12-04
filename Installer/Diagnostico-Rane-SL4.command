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
msg "   RANE SL 4 DIAGNOSTIC                                   " \
    "   DIAGNÓSTICO RANE SL 4                                  "
echo "=========================================================="
echo ""
msg "This writes one text file on your Desktop with what this Mac, the driver and the SL 4 report." \
    "Esto escribe un archivo de texto en tu Escritorio con lo que informan este Mac, el driver y la SL 4."
msg "It keeps no names, serial numbers or personal files. Read it, then attach it to your GitHub issue." \
    "No guarda nombres, números de serie ni archivos personales. Léelo y adjúntalo a tu issue de GitHub."
echo ""
DIR=$(cd "$(dirname "$0")" && pwd)
if [ -f "$DIR/../tools/kit/sl4diag.sh" ]; then
    if bash "$DIR/../tools/kit/sl4diag.sh"; then
        open -t "$(ls -t "$HOME/Desktop"/rane-sl4-diagnostic-*.txt | head -1)" 2>/dev/null
    fi
else
    msg "The diagnostic isn't here: run this command from the download's Installer folder." \
        "El diagnóstico no está aquí: ejecuta este comando desde la carpeta Installer de la descarga."
fi
echo ""
read -p "$(msg "Press ENTER to close this window..." "Pulsa ENTER para cerrar esta ventana...")"
