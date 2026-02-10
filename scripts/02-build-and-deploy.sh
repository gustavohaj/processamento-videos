#!/bin/bash
# Script 02: Build Maven project and deploy Lambda function

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/common.sh"

check_aws_cli
check_aws_credentials

# ============================================================
# Step 1: Build Maven Project
# ============================================================
log_step "Building Maven project..."

cd "${JAVA_PROJECT_DIR}"
mvn clean package -q
log_info "Maven build complete"

JAR_FILE=$(find target -name "*.jar" ! -name "original-*" | head -1)
if [ -z "${JAR_FILE}" ]; then
    log_error "Could not find built JAR file"
    exit 1
fi

JAR_PATH="${JAVA_PROJECT_DIR}/${JAR_FILE}"
log_info "JAR file: ${JAR_PATH} ($(du -h "${JAR_PATH}" | cut -f1))"

# ============================================================
# Step 1b: Upload JAR to S3 (avoids connection timeouts on direct upload)
# ============================================================
log_step "Uploading JAR to S3..."
JAR_S3_KEY="deploy/video-frame-extractor.jar"
aws s3 cp "${JAR_PATH}" "s3://${BUCKET_NAME}/${JAR_S3_KEY}" --region "${AWS_REGION}"
log_info "JAR uploaded to s3://${BUCKET_NAME}/${JAR_S3_KEY}"

# ============================================================
# Step 2: Read Layer ARN
# ============================================================
LAYER_ARN_FILE="${SCRIPTS_DIR}/.layer-arn"
if [ ! -f "${LAYER_ARN_FILE}" ]; then
    log_error "Layer ARN file not found. Run 01-create-infra.sh first."
    exit 1
fi
LAYER_ARN=$(cat "${LAYER_ARN_FILE}")
log_info "Using Layer ARN: ${LAYER_ARN}"

# ============================================================
# Step 3: Create or Update Lambda Function
# ============================================================
log_step "Deploying Lambda function: ${LAMBDA_FUNCTION_NAME}"

FUNCTION_EXISTS=$(aws lambda get-function --function-name "${LAMBDA_FUNCTION_NAME}" --region "${AWS_REGION}" 2>/dev/null && echo "yes" || echo "no")

if [ "${FUNCTION_EXISTS}" = "yes" ]; then
    log_info "Updating existing Lambda function..."

    aws lambda update-function-code \
        --function-name "${LAMBDA_FUNCTION_NAME}" \
        --s3-bucket "${BUCKET_NAME}" \
        --s3-key "${JAR_S3_KEY}" \
        --region "${AWS_REGION}" \
        --query 'FunctionArn' \
        --output text

    # Wait for update to complete
    aws lambda wait function-updated --function-name "${LAMBDA_FUNCTION_NAME}" --region "${AWS_REGION}"

    aws lambda update-function-configuration \
        --function-name "${LAMBDA_FUNCTION_NAME}" \
        --layers "${LAYER_ARN}" \
        --timeout 300 \
        --memory-size 1024 \
        --ephemeral-storage '{"Size": 512}' \
        --environment "Variables={JAVA_TOOL_OPTIONS=-XX:+TieredCompilation -XX:TieredStopAtLevel=1}" \
        --region "${AWS_REGION}" \
        --query 'FunctionArn' \
        --output text

    aws lambda wait function-updated --function-name "${LAMBDA_FUNCTION_NAME}" --region "${AWS_REGION}"

    log_info "Lambda function updated"
else
    log_info "Creating new Lambda function..."

    FUNCTION_ARN=$(aws lambda create-function \
        --function-name "${LAMBDA_FUNCTION_NAME}" \
        --runtime java17 \
        --role "${AWS_ROLE_ARN}" \
        --handler "com.gustavo.videoframe.infrastructure.handler.LambdaHandler::handleRequest" \
        --code "S3Bucket=${BUCKET_NAME},S3Key=${JAR_S3_KEY}" \
        --timeout 300 \
        --memory-size 1024 \
        --ephemeral-storage '{"Size": 512}' \
        --layers "${LAYER_ARN}" \
        --environment "Variables={JAVA_TOOL_OPTIONS=-XX:+TieredCompilation -XX:TieredStopAtLevel=1}" \
        --region "${AWS_REGION}" \
        --query 'FunctionArn' \
        --output text)

    # Wait for function to be active
    aws lambda wait function-active-v2 --function-name "${LAMBDA_FUNCTION_NAME}" --region "${AWS_REGION}"

    log_info "Lambda function created: ${FUNCTION_ARN}"
fi

# ============================================================
# Step 4: Add S3 invoke permission
# ============================================================
log_step "Configuring S3 trigger permission..."

aws lambda add-permission \
    --function-name "${LAMBDA_FUNCTION_NAME}" \
    --statement-id "s3-invoke-permission" \
    --action "lambda:InvokeFunction" \
    --principal "s3.amazonaws.com" \
    --source-arn "arn:aws:s3:::${BUCKET_NAME}" \
    --source-account "${AWS_ACCOUNT_ID}" \
    --region "${AWS_REGION}" 2>/dev/null || log_warn "Permission already exists (this is OK)"

log_info "S3 invoke permission configured"

# ============================================================
# Step 5: Configure S3 event notification
# ============================================================
log_step "Configuring S3 event notification..."

LAMBDA_ARN=$(aws lambda get-function \
    --function-name "${LAMBDA_FUNCTION_NAME}" \
    --region "${AWS_REGION}" \
    --query 'Configuration.FunctionArn' \
    --output text)

NOTIFICATION_CONFIG=$(cat <<EOF
{
    "LambdaFunctionConfigurations": [
        {
            "Id": "VideoUploadTrigger",
            "LambdaFunctionArn": "${LAMBDA_ARN}",
            "Events": ["s3:ObjectCreated:Put", "s3:ObjectCreated:CompleteMultipartUpload"],
            "Filter": {
                "Key": {
                    "FilterRules": [
                        {
                            "Name": "prefix",
                            "Value": "input/"
                        }
                    ]
                }
            }
        }
    ]
}
EOF
)

aws s3api put-bucket-notification-configuration \
    --bucket "${BUCKET_NAME}" \
    --notification-configuration "${NOTIFICATION_CONFIG}" \
    --region "${AWS_REGION}"

log_info "S3 event notification configured"

echo ""
log_info "=== Deployment complete ==="
log_info "Lambda: ${LAMBDA_FUNCTION_NAME}"
log_info "Trigger: s3://${BUCKET_NAME}/input/* -> Lambda"
echo ""
log_info "Next step: Run 03-generate-test-video.sh"
