#!/bin/bash
# Compila "Leggio" e la installa in ~/Applications.
set -euo pipefail
cd "$(dirname "$0")"

# I messaggi sono in italiano sui Mac in italiano, in inglese sugli altri.
case "$(defaults read -g AppleLanguages 2>/dev/null | sed -n 2p)" in *it*) IN_ITALIANO=1;; *) IN_ITALIANO=0;; esac
di() { if [ $IN_ITALIANO = 1 ]; then echo "$1"; else echo "$2"; fi; }

APP_NAME="Leggio"
EXE="Leggio"
DEST="$HOME/Applications/$APP_NAME.app"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT

di "→ Controllo il Mac…" "→ Checking the Mac…"
MACOS_VERSION="$(sw_vers -productVersion)"
if [ "${MACOS_VERSION%%.*}" -lt 26 ]; then
    di "✗ Serve macOS 26 (Tahoe) o successivo. Questo Mac ha macOS $MACOS_VERSION." "✗ Leggio needs macOS 26 (Tahoe) or later. This Mac has macOS $MACOS_VERSION."
    exit 1
fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
    di "✗ Mancano gli strumenti da riga di comando di Xcode. Esegui:  xcode-select --install" "✗ The Xcode Command Line Tools are missing. Run:  xcode-select --install"
    di "  poi rilancia questo script." "  then run this script again."
    exit 1
fi
SWIFT=(xcrun swiftc -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macos26.0" -lxml2)

# App, prove e icona non dipendono l'una dall'altra: si preparano insieme.
di "→ Compilo l'app e la provo con appunti inventati (la tua libreria non viene toccata)…" "→ Building the app and testing it on made-up notes (your library is not touched)…"
"${SWIFT[@]}" -O Sorgenti/*.swift -o "$BUILD/$EXE" 2>"$BUILD/errori" &
APP_JOB=$!
(xcrun swift icona.swift "$BUILD/AppIcon.iconset" && iconutil -c icns "$BUILD/AppIcon.iconset" -o "$BUILD/AppIcon.icns") >/dev/null 2>&1 &
ICON_JOB=$!
# Anche le prove con -O: devono girare sullo stesso codice che si installa.
"${SWIFT[@]}" -O Sorgenti/{Lingua,Convertitore,Fusione,Portachiavi,Esporta,Fonti,Libreria,Claude,Traduttore,Ponte,Server,Finestra}.swift Prove/*.swift -o "$BUILD/prove"
# Sei gruppi di prove insieme: l’app sul Mac, l’accesso dal tablet, cartelle e paper, le modifiche proposte da Claude, la mappa, e tutto il resto.
PROVE=()
for g in app tablet paper chat novita mappa; do "$BUILD/prove" $g & PROVE+=($!); done
RIUSCITE=1
for p in "${PROVE[@]}"; do wait "$p" || RIUSCITE=0; done
if [ $RIUSCITE = 0 ]; then
    di "  ! Qualche prova non è riuscita. Installo lo stesso l'app, ma guarda le righe qui sopra." "  ! Some tests failed. Installing the app anyway, but check the lines above."
fi
if ! wait $APP_JOB; then
    di "✗ L'app non si compila:" "✗ The app does not build:"
    cat "$BUILD/errori"
    exit 1
fi
wait $ICON_JOB || di "  (icona saltata, l'app funziona lo stesso)" "  (icon skipped, the app still works)"

di "→ Installo in ${DEST}…" "→ Installing in ${DEST}…"
if pkill -x "$EXE" >/dev/null 2>&1; then
    # Aspetta che la versione aperta salvi e si chiuda.
    for _ in $(seq 40); do pgrep -x "$EXE" >/dev/null || break; sleep 0.1; done
    pkill -9 -x "$EXE" >/dev/null 2>&1 || true
fi
rm -rf "$DEST"
mkdir -p "$DEST/Contents/MacOS" "$DEST/Contents/Resources"
cp "$BUILD/$EXE" "$DEST/Contents/MacOS/"
cp Info.plist "$DEST/Contents/"
cp -R Interfaccia "$DEST/Contents/Resources/"
if [ -f "$BUILD/AppIcon.icns" ]; then cp "$BUILD/AppIcon.icns" "$DEST/Contents/Resources/"; fi
xattr -cr "$DEST" >/dev/null 2>&1 || true
codesign --force --sign - "$DEST" >/dev/null 2>&1 || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1 || true

di "✓ Fatto! Apro l'app…" "✓ Done! Opening the app…"
open "$DEST"
