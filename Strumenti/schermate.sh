#!/bin/bash
# Rifà le schermate del README e della guida, su una libreria di prova. Uso: bash Strumenti/schermate.sh [en|it] [gruppo…]
# Le risposte sono di Claude: servono Claude Code con l'accesso fatto e Internet, e si consuma un po' del proprio piano.
set -euo pipefail
cd "$(dirname "$0")/.."
LINGUA="${1:-en}"; shift || true
GRUPPI=("$@"); [ ${#GRUPPI[@]} -gt 0 ] || GRUPPI=(inizio appunti margine scrivere mappa tablet paper)
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "docs/images/$LINGUA" "$T/copioni" "$T/png" "$T/salvati"
xcrun swiftc -O -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macos26.0" -lxml2 Sorgenti/{Lingua,Convertitore,Fusione,Portachiavi,Esporta,Fonti,Libreria,Claude,Traduttore,Ponte,Server,Finestra}.swift Strumenti/foto.swift -o "$T/foto" 2>"$T/errori" || { cat "$T/errori"; exit 1; }
python3 Strumenti/copioni.py "$LINGUA" "$T/copioni"
for g in "${GRUPPI[@]}"; do
    mkdir -p "$T/$g"
    # Gli appunti sono in inglese: si traducono in italiano.
    echo "{\"lingua\":\"$LINGUA\",\"traduciIn\":\"it\"}" > "$T/$g/impostazioni.json"
    case $g in inizio) FILE=();; mappa) FILE=(Strumenti/esempi/mappa/*.md);; *) FILE=(Strumenti/esempi/*.md);; esac
    LEGGIO_PORTACHIAVI=leggio-schermate LEGGIO_SALVA="$T/salvati" "$T/foto" "$T/$g" Interfaccia "$T/copioni/$g.json" "$T/png" ${FILE[@]+"${FILE[@]}"} > "$T/$g.txt" 2>&1 &
done
wait
for g in "${GRUPPI[@]}"; do echo "== $g"; grep -v attributedString "$T/$g.txt" || true; done
for f in "$T"/png/*.png; do
    # Un filo di bordo: su una pagina bianca le schermate chiare si perderebbero.
    sips -Z 1600 "$f" >/dev/null
    read -r l a < <(sips -g pixelWidth -g pixelHeight "$f" | awk '/pixel/ { printf "%s ", $2 } END { print "" }')
    sips --padToHeightWidth $((a + 4)) $((l + 4)) --padColor C9CFCB "$f" >/dev/null 2>&1
    sips -s format jpeg -s formatOptions 80 "$f" --out "docs/images/$LINGUA/$(basename "$f" .png).jpg" >/dev/null
done
