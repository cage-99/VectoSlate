#!/bin/bash
set -uo pipefail

# Set ROOT_DIR from current directory (script should be run from InkWand root)
ROOT_DIR=$(pwd)

# Ensure IPA is built if missing
IPA_PATH="$ROOT_DIR/Apps/iPad/xtool/VectoSlate.ipa"
if [ ! -f "$IPA_PATH" ]; then
  echo "IPA not found, building..."
  cd "$ROOT_DIR/Apps/iPad"
  xtool dev build --ipa
  if [ $? -ne 0 ]; then
    echo "Build failed"
    exit 1
  fi
fi

# Setup sideloop - handle existing directory
SIDELOOP_DIR="$HOME/Documents/sideloop"
if [ -d "$SIDELOOP_DIR" ]; then
  echo " sideloop directory exists, updating..."
  cd "$SIDELOOP_DIR"
  git pull origin main 2>/dev/null || git checkout main 2>/dev/null || true
else
  echo "Cloning sideloop..."
  cd "$HOME/Documents"
  git clone https://github.com/filippofinke/sideloop.git
  cd sideloop
  cp .env.example .env
fi

# Stop usbmuxd before starting sideloop container (sideloop manages usbmux internally)
systemctl stop usbmuxd.service 2>/dev/null || true

# Start sideloop container if not running
if ! docker ps --filter "name=sideloop" --format '{{.Names}}' | grep -q sideloop; then
  echo "Starting sideloop container..."
  cd "$SIDELOOP_DIR"
  docker compose up -d --build
else
  echo "Sideloop container already running..."
  cd "$SIDELOOP_DIR"
  docker compose up -d
fi

# Prompt for Apple ID
read -p "Apple ID Email: " email
read -p "Apple ID Password: " password

# Run sideloop.sh from InkWand root - this runs inside the Docker container
echo "Installing IPA on iPad via sideloop..."
"$ROOT_DIR/sideloop.sh" "$IPA_PATH" "$email" "$password"

# Clean up: stop and remove docker container
docker stop sideloop 2>/dev/null || true
docker rm sideloop 2>/dev/null || true
# Restart usbmuxd
systemctl start usbmuxd.service 2>/dev/null || true

echo "✅ Build complete! IPA is ready at $IPA_PATH"
echo "✅ Docker container cleaned up, usbmuxd restarted"