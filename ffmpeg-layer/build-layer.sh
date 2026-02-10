#!/bin/bash
# Build FFmpeg Lambda Layer
# Downloads a static FFmpeg binary and packages it as a Lambda Layer ZIP

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${SCRIPT_DIR}/build"
OUTPUT_ZIP="${SCRIPT_DIR}/ffmpeg-layer.zip"

FFMPEG_URL="https://johnvansickle.com/ffmpeg/releases/ffmpeg-release-amd64-static.tar.xz"

echo "[INFO] Building FFmpeg Lambda Layer..."

# Clean previous build
rm -rf "${BUILD_DIR}"
mkdir -p "${BUILD_DIR}/bin"

# Download FFmpeg static build
echo "[INFO] Downloading FFmpeg static binary..."
cd "${BUILD_DIR}"
curl -L -o ffmpeg.tar.xz "${FFMPEG_URL}"

# Extract only the ffmpeg binary
echo "[INFO] Extracting FFmpeg binary..."
tar xf ffmpeg.tar.xz
FFMPEG_DIR=$(find . -maxdepth 1 -type d -name "ffmpeg-*" | head -1)

if [ -z "${FFMPEG_DIR}" ]; then
    echo "[ERROR] Could not find extracted FFmpeg directory"
    exit 1
fi

cp "${FFMPEG_DIR}/ffmpeg" bin/ffmpeg
chmod 755 bin/ffmpeg

echo "[INFO] FFmpeg binary size: $(du -h bin/ffmpeg | cut -f1)"

# Create Layer ZIP
echo "[INFO] Creating Layer ZIP..."
cd "${BUILD_DIR}"
rm -f "${OUTPUT_ZIP}"
python3 -c "
import zipfile, os
with zipfile.ZipFile('${OUTPUT_ZIP}', 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
    for root, dirs, files in os.walk('bin'):
        for f in files:
            filepath = os.path.join(root, f)
            zf.write(filepath)
"

echo "[INFO] Layer ZIP created: ${OUTPUT_ZIP}"
echo "[INFO] Layer ZIP size: $(du -h "${OUTPUT_ZIP}" | cut -f1)"

# Cleanup
rm -rf "${BUILD_DIR}"

echo "[INFO] FFmpeg layer build complete!"
