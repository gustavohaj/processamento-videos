#!/bin/bash
# Script 05: Cleanup all AWS resources

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/common.sh"

check_aws_cli
check_aws_credentials

echo ""
log_warn "This will delete ALL resources created by this project:"
log_warn "  - Lambda function: ${LAMBDA_FUNCTION_NAME}"
log_warn "  - Lambda layer: ${LAMBDA_LAYER_NAME}"
log_warn "  - S3 bucket: ${BUCKET_NAME} (and all contents)"
echo ""
read -p "Are you sure? (y/N): " CONFIRM
if [ "${CONFIRM}" != "y" ] && [ "${CONFIRM}" != "Y" ]; then
    log_info "Cleanup cancelled"
    exit 0
fi

# ============================================================
# Step 1: Remove S3 notification configuration
# ============================================================
log_step "Removing S3 event notification..."
aws s3api put-bucket-notification-configuration \
    --bucket "${BUCKET_NAME}" \
    --notification-configuration '{}' \
    --region "${AWS_REGION}" 2>/dev/null || log_warn "Could not remove notification config"

# ============================================================
# Step 2: Delete Lambda function
# ============================================================
log_step "Deleting Lambda function: ${LAMBDA_FUNCTION_NAME}"
aws lambda delete-function \
    --function-name "${LAMBDA_FUNCTION_NAME}" \
    --region "${AWS_REGION}" 2>/dev/null || log_warn "Lambda function not found or already deleted"
log_info "Lambda function deleted"

# ============================================================
# Step 3: Delete Lambda Layer versions
# ============================================================
log_step "Deleting Lambda Layer versions: ${LAMBDA_LAYER_NAME}"

LAYER_VERSIONS=$(aws lambda list-layer-versions \
    --layer-name "${LAMBDA_LAYER_NAME}" \
    --region "${AWS_REGION}" \
    --query 'LayerVersions[*].Version' \
    --output text 2>/dev/null)

if [ -n "${LAYER_VERSIONS}" ] && [ "${LAYER_VERSIONS}" != "None" ]; then
    for VERSION in ${LAYER_VERSIONS}; do
        aws lambda delete-layer-version \
            --layer-name "${LAMBDA_LAYER_NAME}" \
            --version-number "${VERSION}" \
            --region "${AWS_REGION}"
        log_info "Deleted layer version: ${VERSION}"
    done
else
    log_warn "No layer versions found"
fi

# ============================================================
# Step 4: Empty and delete S3 bucket
# ============================================================
log_step "Emptying S3 bucket: ${BUCKET_NAME}"
aws s3 rm "s3://${BUCKET_NAME}" --recursive --region "${AWS_REGION}" 2>/dev/null || log_warn "Bucket empty or not found"

log_step "Deleting S3 bucket: ${BUCKET_NAME}"
aws s3api delete-bucket \
    --bucket "${BUCKET_NAME}" \
    --region "${AWS_REGION}" 2>/dev/null || log_warn "Bucket not found or already deleted"
log_info "Bucket deleted"

# ============================================================
# Step 5: Cleanup local files
# ============================================================
log_step "Cleaning up local files..."
rm -f "${SCRIPTS_DIR}/.layer-arn"
rm -f "${FFMPEG_LAYER_DIR}/ffmpeg-layer.zip"
log_info "Local files cleaned"

echo ""
log_info "=== Cleanup complete ==="
