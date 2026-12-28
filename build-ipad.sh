#!/bin/bash
set -uo pipefail

ROOT_DIR=$(pwd)

# Ensure IPA is built if missing

echo ""
echo "Building iPad App..."
echo ""

cd Apps/iPad

xtool dev build --ipa

cd ../..

IPA_PATH="$ROOT_DIR/Apps/iPad/xtool/VectoSlate.ipa"

#if [ ! -f "$IPA_PATH" ]; then
#  echo "IPA not found, building..."
#  cd "$ROOT_DIR/Apps/iPad"
#  xtool dev build --ipa
#  if [ $? -ne 0 ]; then
#    echo "Build failed"
#    exit 1
#  fi
#fi

# Setup sideloop - handle existing directory OLD
#SIDELOOP_DIR="$HOME/Documents/sideloop"
#if [ -d "$SIDELOOP_DIR" ]; then
#  echo "sideloop directory exists, updating..."
#  cd "$SIDELOOP_DIR"
#  #git pull origin main 2>/dev/null || true
#else
#  echo "Cloning sideloop..."
#  cd "$HOME/Documents"
#  git clone https://github.com/filippofinke/sideloop.git
#  cd sideloop
#  cp .env.example .env
#fi

# STOP host usbmuxd completely so sideloop can claim the USB device
# Kill running usbmuxd processes forcefully
#pkill -9 usbmuxd 2>/dev/null || true
# Disable systemd socket so it doesn't restart
#systemctl stop usbmuxd.socket usbmuxd.service 2>/dev/null || true
# Remove socket files
#rm -f /run/usbmuxd /var/run/usbmuxd 2>/dev/null || true
# Wait for USB busses to fully release
#sleep 5

# Start sideloop container if not running
#if ! docker ps --filter "name=sideloop" --format '{{.Names}}' | grep -q sideloop; then
#  echo "Starting sideloop container..."
#  cd "$SIDELOOP_DIR"
#  docker compose up -d
#else
#  echo "Sideloop container already running..."
#  cd "$SIDELOOP_DIR"
#  docker compose up -d
#fi

# Try to read credentials from login.txt silently (never output the values)
#EMAIL=""
#PASSWORD=""

#LOGIN_FILE="$ROOT_DIR/login.txt"

#if [ -f "$LOGIN_FILE" ]; then
#  EMAIL=$(grep '^EMAIL:' "$LOGIN_FILE" 2>/dev/null | sed 's/^EMAIL:[[:space:]]*//' | tr -d '\r')
#  PASSWORD=$(grep '^PASSWORD:' "$LOGIN_FILE" 2>/dev/null | sed 's/^PASSWORD:[[:space:]]*//' | tr -d '\r')
#else
#  echo "Fehler: Datei $LOGIN_FILE nicht gefunden!"
#fi
# If no credentials from file, prompt interactively
#if [ -z "$EMAIL" ]; then
#  read -p "Apple ID Email: " EMAIL
#fi
#if [ -z "$PASSWORD" ]; then
#  read -p "Apple ID Password: " PASSWORD
#fi

# Run sideloop.sh from InkWand root - this runs inside the Docker container
#echo ""
#read -p "Please pull out the USB cable of the iPad and reconnect it. Then press Enter."
#echo ""
echo "Installing IPA on iPad via xtool..."
xtool install "$IPA_PATH"

# Clean up: stop and remove docker container
#docker stop sideloop 2>/dev/null || true
#docker rm sideloop 2>/dev/null || true
# Restart host usbmuxd
#systemctl start usbmuxd.service 2>/dev/null || true

echo "✅ Build complete! IPA is ready at $IPA_PATH"
echo "✅ Docker container cleaned up, usbmuxd restarted"
