#!/bin/bash
# Script 01: Create S3 bucket and publish FFmpeg Lambda Layer

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/common.sh"

check_aws_cli
check_aws_credentials

# ============================================================
# Step 1: Create S3 Bucket
# ============================================================
log_step "Creating S3 bucket: ${BUCKET_NAME}"

if aws s3api head-bucket --bucket "${BUCKET_NAME}" 2>/dev/null; then
    log_warn "Bucket ${BUCKET_NAME} already exists"
else
    # us-east-1 does not use LocationConstraint
    aws s3api create-bucket \
        --bucket "${BUCKET_NAME}" \
        --region "${AWS_REGION}"
    log_info "Bucket created: ${BUCKET_NAME}"
fi

# Create prefix structure
log_step "Creating bucket prefixes..."
aws s3api put-object --bucket "${BUCKET_NAME}" --key "input/" --content-length 0
aws s3api put-object --bucket "${BUCKET_NAME}" --key "output/" --content-length 0
log_info "Prefixes input/ and output/ created"

# ============================================================
# Step 2: Build and Publish FFmpeg Layer
# ============================================================
log_step "Building FFmpeg Layer..."

LAYER_ZIP="${FFMPEG_LAYER_DIR}/ffmpeg-layer.zip"

if [ ! -f "${LAYER_ZIP}" ]; then
    bash "${FFMPEG_LAYER_DIR}/build-layer.sh"
else
    log_warn "FFmpeg layer ZIP already exists, skipping build"
fi

log_step "Uploading FFmpeg Layer ZIP to S3..."

LAYER_S3_KEY="layers/ffmpeg-layer.zip"

# Upload with smaller chunks and retries to handle unstable connections
MAX_RETRIES=3
RETRY=0
while [ ${RETRY} -lt ${MAX_RETRIES} ]; do
    if aws s3 cp "${LAYER_ZIP}" "s3://${BUCKET_NAME}/${LAYER_S3_KEY}" \
        --region "${AWS_REGION}" \
        --expected-size "$(stat -c%s "${LAYER_ZIP}")" 2>&1; then
        log_info "Layer ZIP uploaded to s3://${BUCKET_NAME}/${LAYER_S3_KEY}"
        break
    fi
    RETRY=$((RETRY + 1))
    if [ ${RETRY} -lt ${MAX_RETRIES} ]; then
        log_warn "Upload failed, retrying (${RETRY}/${MAX_RETRIES})..."
        sleep 5
    else
        log_error "Failed to upload layer ZIP after ${MAX_RETRIES} attempts"
        exit 1
    fi
done

log_step "Publishing FFmpeg Layer to AWS..."

LAYER_ARN=$(aws lambda publish-layer-version \
    --layer-name "${LAMBDA_LAYER_NAME}" \
    --description "FFmpeg static binary for video processing" \
    --content "S3Bucket=${BUCKET_NAME},S3Key=${LAYER_S3_KEY}" \
    --compatible-runtimes java17 \
    --region "${AWS_REGION}" \
    --query 'LayerVersionArn' \
    --output text)

log_info "FFmpeg Layer published: ${LAYER_ARN}"

# Save layer ARN for later use
echo "${LAYER_ARN}" > "${SCRIPTS_DIR}/.layer-arn"
log_info "Layer ARN saved to ${SCRIPTS_DIR}/.layer-arn"

echo ""
log_info "=== Infrastructure creation complete ==="
log_info "Bucket: s3://${BUCKET_NAME}"
log_info "Layer ARN: ${LAYER_ARN}"
echo ""
log_info "Next step: Run 02-build-and-deploy.sh"
