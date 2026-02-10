#!/bin/bash
# Script 03: Generate test video with ffmpeg

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/common.sh"

# Parameters
DURATION="${1:-10}"
VIDEO_NAME="${2:-test-video}"
OUTPUT_FILE="${TEST_VIDEOS_DIR}/${VIDEO_NAME}.mp4"

# Check ffmpeg is available locally
if ! command -v ffmpeg &> /dev/null; then
    log_error "FFmpeg is not installed locally. Install it first: sudo apt install ffmpeg"
    exit 1
fi

mkdir -p "${TEST_VIDEOS_DIR}"

log_step "Generating test video: ${OUTPUT_FILE}"
log_info "Duration: ${DURATION}s"

# Generate a test video with:
# - Color bars (testsrc)
# - Timestamp overlay showing the current second
# - H.264 codec, 640x480, 30fps
ffmpeg -y \
    -f lavfi -i "testsrc=duration=${DURATION}:size=640x480:rate=30" \
    -vf "drawtext=fontsize=60:fontcolor=white:boxcolor=black@0.7:box=1:x=(w-text_w)/2:y=(h-text_h)/2:text='Frame %{n} | Time %{pts\:hms}'" \
    -c:v libx264 \
    -crf 28 \
    -preset fast \
    -pix_fmt yuv420p \
    "${OUTPUT_FILE}" 2>&1 | tail -5

if [ -f "${OUTPUT_FILE}" ]; then
    FILE_SIZE=$(du -h "${OUTPUT_FILE}" | cut -f1)
    log_info "Test video created: ${OUTPUT_FILE} (${FILE_SIZE})"
    log_info "Video info:"
    ffprobe -v quiet -print_format json -show_format -show_streams "${OUTPUT_FILE}" 2>/dev/null | \
        python3 -c "
import json, sys
data = json.load(sys.stdin)
stream = data['streams'][0]
fmt = data['format']
print(f'  Resolution: {stream[\"width\"]}x{stream[\"height\"]}')
print(f'  Duration: {float(fmt[\"duration\"]):.1f}s')
print(f'  Size: {int(fmt[\"size\"])/1024:.1f} KB')
print(f'  Codec: {stream[\"codec_name\"]}')
" 2>/dev/null || true
else
    log_error "Failed to generate test video"
    exit 1
fi

echo ""
log_info "Next step: Run 04-upload-and-monitor.sh ${VIDEO_NAME}.mp4"
