docker run -it --name sweetpad-builder   --privileged   -e DEBIAN_FRONTEND=noninteractive   -v /dev/bus/usb:/dev/bus/usb   -v /home:/home:ro   -v "$(pwd):/workspace"   -w /workspace   ubuntu:24.04 bash -c '
    set -e
    trap "kill $(jobs -p) 2>/dev/null || true" EXIT

    echo "=== 1. Pakete & SweetPad installieren ==="
    apt-get update -qq && apt-get install -y -qq curl jq usbmuxd libimobiledevice-utils python3-pip
    pip3 install --break-system-packages -q pymobiledevice3

    VER=$(curl -s https://api.github.com/repos/sweetpad-dev/sweetpad/releases | jq -r "[.[] | select(.tag_name | startswith(\"cli-v\"))][0].tag_name" | sed "s/cli-v//")
    curl -fsSL "https://github.com/sweetpad-dev/sweetpad/releases/download/cli-v${VER}/sweetpad_${VER}-1_amd64.deb" -o /tmp/sweetpad.deb
    apt-get install -y -qq /tmp/sweetpad.deb

    echo ""
    echo "=== 2. Apple Developer Login ==="
    read -p "Login-Methode wählen (1 = Passwort/2FA, 2 = Session-Datei vom Host): " AUTH_CHOICE
    if [ "$AUTH_CHOICE" = "2" ]; then
      read -p "Pfad zur Session-Datei auf dem Host: " SESSION_PATH
      mkdir -p ~/.sweetpad
      cp "$SESSION_PATH" ~/.sweetpad/session.json
      echo "Session-Datei erfolgreich übernommen."
    else
      read -p "Apple-ID (E-Mail) eingeben: " APPLE_ID
      sweetpad auth login --apple-id "$APPLE_ID"
    fi

    echo ""
    echo "=== 3. Apple SDK einrichten ==="
    read -p "Pfad zur SDK-Datei (z.B. /home/kage/.../apple-sdk.tar.gz): " SDK_PATH
    sweetpad setup --sdk "$SDK_PATH" --non-interactive

    echo ""
    echo "=== 4. Projekt & Scheme wählen ==="
    read -p "Name des .xcodeproj (z.B. App.xcodeproj): " PROJ_NAME
    sweetpad scheme list --project "$PROJ_NAME"
    read -p "Gewünschtes Scheme eingeben: " SCHEME_NAME

    echo ""
    echo "=== 5. USB-Dienst starten & iPad suchen ==="
    usbmuxd -f &
    sleep 2
    echo "Verfügbare Geräte (iPad jetzt entsperren und diesem Computer vertrauen):"
    sweetpad devices
    read -p "UDID oder exakten Namen des iPads eingeben: " DEVICE_ID

    echo ""
    echo "=== 6. Projekt bauen, installieren & auf dem iPad starten ==="
    sweetpad run --project "$PROJ_NAME" --scheme "$SCHEME_NAME" --on "$DEVICE_ID"
  ' ; docker stop sweetpad-builder && docker rm sweetpad-builder
