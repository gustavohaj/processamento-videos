#!/bin/bash
# Script 04: Upload video to S3 and monitor processing

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/common.sh"

check_aws_cli
check_aws_credentials

# Parameters
VIDEO_FILE="${1:-test-video.mp4}"
VIDEO_PATH="${TEST_VIDEOS_DIR}/${VIDEO_FILE}"

if [ ! -f "${VIDEO_PATH}" ]; then
    # Try as absolute/relative path
    VIDEO_PATH="${1}"
    if [ ! -f "${VIDEO_PATH}" ]; then
        log_error "Video file not found: ${1:-test-video.mp4}"
        log_info "Usage: $0 <video-filename>"
        log_info "Example: $0 test-video.mp4"
        exit 1
    fi
    VIDEO_FILE=$(basename "${VIDEO_PATH}")
fi

# Extract base name for output key
BASE_NAME="${VIDEO_FILE%.*}"
S3_INPUT_KEY="input/${VIDEO_FILE}"
S3_OUTPUT_KEY="output/${BASE_NAME}.zip"

# ============================================================
# Step 1: Upload video to S3
# ============================================================
log_step "Uploading video to S3..."
log_info "Source: ${VIDEO_PATH}"
log_info "Destination: s3://${BUCKET_NAME}/${S3_INPUT_KEY}"

aws s3 cp "${VIDEO_PATH}" "s3://${BUCKET_NAME}/${S3_INPUT_KEY}" --region "${AWS_REGION}"
log_info "Upload complete"

# ============================================================
# Step 2: Poll for output ZIP
# ============================================================
log_step "Waiting for Lambda to process video..."
log_info "Expected output: s3://${BUCKET_NAME}/${S3_OUTPUT_KEY}"

MAX_WAIT=300
INTERVAL=5
ELAPSED=0

while [ ${ELAPSED} -lt ${MAX_WAIT} ]; do
    if aws s3api head-object --bucket "${BUCKET_NAME}" --key "${S3_OUTPUT_KEY}" --region "${AWS_REGION}" 2>/dev/null; then
        log_info "Output ZIP found!"
        break
    fi

    echo -n "."
    sleep ${INTERVAL}
    ELAPSED=$((ELAPSED + INTERVAL))
done
echo ""

if [ ${ELAPSED} -ge ${MAX_WAIT} ]; then
    log_error "Timeout waiting for output after ${MAX_WAIT}s"
    log_info "Checking CloudWatch logs for errors..."

    LOG_GROUP="/aws/lambda/${LAMBDA_FUNCTION_NAME}"
    aws logs describe-log-streams \
        --log-group-name "${LOG_GROUP}" \
        --order-by LastEventTime \
        --descending \
        --limit 1 \
        --region "${AWS_REGION}" \
        --query 'logStreams[0].logStreamName' \
        --output text 2>/dev/null | xargs -I{} \
    aws logs get-log-events \
        --log-group-name "${LOG_GROUP}" \
        --log-stream-name "{}" \
        --limit 30 \
        --region "${AWS_REGION}" \
        --query 'events[*].message' \
        --output text 2>/dev/null || log_warn "Could not fetch logs"

    exit 1
fi

# ============================================================
# Step 3: Download and inspect output
# ============================================================
log_step "Downloading output ZIP..."

OUTPUT_DIR="${PROJECT_ROOT}/test-videos/output"
mkdir -p "${OUTPUT_DIR}"
OUTPUT_PATH="${OUTPUT_DIR}/${BASE_NAME}.zip"

aws s3 cp "s3://${BUCKET_NAME}/${S3_OUTPUT_KEY}" "${OUTPUT_PATH}" --region "${AWS_REGION}"

log_info "Downloaded to: ${OUTPUT_PATH}"
log_info "ZIP contents:"
unzip -l "${OUTPUT_PATH}"

# ============================================================
# Step 4: Show CloudWatch logs
# ============================================================
log_step "Fetching CloudWatch logs..."

LOG_GROUP="/aws/lambda/${LAMBDA_FUNCTION_NAME}"

LATEST_STREAM=$(aws logs describe-log-streams \
    --log-group-name "${LOG_GROUP}" \
    --order-by LastEventTime \
    --descending \
    --limit 1 \
    --region "${AWS_REGION}" \
    --query 'logStreams[0].logStreamName' \
    --output text 2>/dev/null)

if [ -n "${LATEST_STREAM}" ] && [ "${LATEST_STREAM}" != "None" ]; then
    log_info "Log stream: ${LATEST_STREAM}"
    echo "---"
    aws logs get-log-events \
        --log-group-name "${LOG_GROUP}" \
        --log-stream-name "${LATEST_STREAM}" \
        --limit 50 \
        --region "${AWS_REGION}" \
        --query 'events[*].message' \
        --output text 2>/dev/null || log_warn "Could not fetch log events"
    echo "---"
else
    log_warn "No log streams found"
fi

echo ""
log_info "=== Processing complete ==="
log_info "Input: s3://${BUCKET_NAME}/${S3_INPUT_KEY}"
log_info "Output: s3://${BUCKET_NAME}/${S3_OUTPUT_KEY}"
log_info "Local: ${OUTPUT_PATH}"
