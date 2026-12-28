#!/usr/bin/env bash
set -e

IPA_PATH="$1"
APPLE_ID="$2"
APPLE_PW="$3"
CONTAINER="sideloop"

if [ -z "$IPA_PATH" ] || [ -z "$APPLE_ID" ] || [ -z "$APPLE_PW" ]; then
  echo "Nutzung: $0 <pfad/zur/datei.ipa> <apple-id> <passwort>"
  exit 1
fi

if [ ! -f "$IPA_PATH" ]; then
  echo "❌ Datei nicht gefunden: $IPA_PATH"
  exit 1
fi

echo "🔍 Suche verbundene iOS/iPadOS-Geräte im Container '$CONTAINER'..."
# Schneidet ' (USB)' oder ' (Network)' sauber ab, sodass nur die reine UDID übrig bleibt
mapfile -t UDIDS < <(docker exec "$CONTAINER" idevice_id -l -n 2>/dev/null | awk '{print $1}' | tr -d '\r' | awk 'NF' | sort -u)

if [ ${#UDIDS[@]} -eq 0 ]; then
  echo "❌ Kein Gerät gefunden! Bitte iPhone/iPad per USB anschließen, entsperren und prüfen, ob Host-usbmuxd gestoppt ist."
  exit 1
elif [ ${#UDIDS[@]} -eq 1 ]; then
  SELECTED_UDID="${UDIDS[0]}"
  DEV_NAME=$(docker exec "$CONTAINER" ideviceinfo -u "$SELECTED_UDID" -k DeviceName 2>/dev/null | tr -d '\r' || echo "Unbekannt")
  echo "✅ Ein Gerät gefunden: $DEV_NAME ($SELECTED_UDID)"
else
  echo "📱 Mehrere Geräte gefunden. Bitte wähle eines aus:"
  for i in "${!UDIDS[@]}"; do
    DEV_NAME=$(docker exec "$CONTAINER" ideviceinfo -u "${UDIDS[$i]}" -k DeviceName 2>/dev/null | tr -d '\r' || echo "Unbekannt")
    echo "  [$((i+1))] $DEV_NAME (${UDIDS[$i]})"
  done
  read -rp "Nummer eingeben (1-${#UDIDS[@]}): " CHOICE
  if ! [[ "$CHOICE" =~ ^[0-9]+$ ]] || [ "$CHOICE" -lt 1 ] || [ "$CHOICE" -gt ${#UDIDS[@]} ]; then
    echo "❌ Ungültige Auswahl."
    exit 1
  fi
  SELECTED_UDID="${UDIDS[$((CHOICE-1))]}"
fi

echo "🔗 Prüfe Pairing-Status für $SELECTED_UDID..."
if ! docker exec "$CONTAINER" idevicepair -u "$SELECTED_UDID" validate >/dev/null 2>&1; then
  echo "⚠️  Bitte entsperre dein Gerät und tippe auf 'Diesem Computer vertrauen'..."
  until docker exec "$CONTAINER" idevicepair -u "$SELECTED_UDID" pair; do
    sleep 3
  done
  echo "✅ Gerät erfolgreich gepairt!"
fi

# WLAN-Sync aktivieren
docker exec "$CONTAINER" idevicepair -u "$SELECTED_UDID" wifi on >/dev/null 2>&1 || true

echo "📦 Kopiere IPA in den Container und starte Installation..."
docker cp "$IPA_PATH" "$CONTAINER:/tmp/upload.ipa"
docker exec -it "$CONTAINER" AltServer -u "$SELECTED_UDID" -a "$APPLE_ID" -p "$APPLE_PW" /tmp/upload.ipa
docker exec "$CONTAINER" rm -f /tmp/upload.ipa
