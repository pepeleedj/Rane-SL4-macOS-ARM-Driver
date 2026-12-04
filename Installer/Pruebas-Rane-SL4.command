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
msg "   RANE SL 4 TEST KIT                                     " \
    "   KIT DE PRUEBAS RANE SL 4                               "
echo "=========================================================="
echo ""
msg "Never test before a gig. The kit checks the driver, then asks you a few short questions and steps:" \
    "Nunca pruebes antes de una actuación. El kit comprueba el driver y después te hace unas preguntas y pasos cortos:"
msg "listen for a quiet tone, flip a switch, and (if you use it) Serato DJ Pro 2.5.5 with the SAMPLE RATE switch." \
    "escuchar un tono suave, mover un interruptor y (si lo usas) Serato DJ Pro 2.5.5 con el interruptor SAMPLE RATE."
msg "It takes about 10 minutes. Any question can be skipped: press Enter without typing anything." \
    "Tarda unos 10 minutos. Cualquier pregunta se puede saltar: pulsa Enter sin escribir nada."
msg "Keep your mixer's master, booth and headphone levels low. Nothing is written to the SL 4." \
    "Mantén bajos el master, la cabina y los auriculares de tu mezclador. No se escribe nada en la SL 4."
msg "At the end, one zip of results appears on your Desktop, to attach to a GitHub issue." \
    "Al final aparece en tu Escritorio un zip con los resultados, para adjuntarlo a un issue de GitHub."
echo ""
DIR=$(cd "$(dirname "$0")" && pwd)
if [ -f "$DIR/../tools/kit/sl4kit.sh" ]; then
    bash "$DIR/../tools/kit/sl4kit.sh"
else
    msg "The test kit isn't here: run this command from the download's Installer folder." \
        "El kit de pruebas no está aquí: ejecuta este comando desde la carpeta Installer de la descarga."
fi
echo ""
read -p "$(msg "Press ENTER to close this window..." "Pulsa ENTER para cerrar esta ventana...")"
