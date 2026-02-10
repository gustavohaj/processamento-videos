#!/bin/bash
# Common variables and functions for all scripts

set -euo pipefail

# AWS Configuration
export AWS_REGION="us-east-1"
export AWS_ACCOUNT_ID="228002272449"
export AWS_ROLE_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:role/LabRole"

# Resource names
export BUCKET_NAME="storage-video-frame-gustavo"
export LAMBDA_FUNCTION_NAME="video-frame-extractor"
export LAMBDA_LAYER_NAME="ffmpeg-layer"

# Paths
export PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export JAVA_PROJECT_DIR="${PROJECT_ROOT}/video-frame-extractor"
export SCRIPTS_DIR="${PROJECT_ROOT}/scripts"
export FFMPEG_LAYER_DIR="${PROJECT_ROOT}/ffmpeg-layer"
export TEST_VIDEOS_DIR="${PROJECT_ROOT}/test-videos"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_step() {
    echo -e "${BLUE}[STEP]${NC} $1"
}

check_aws_cli() {
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI is not installed"
        exit 1
    fi
    log_info "AWS CLI found: $(aws --version 2>&1 | head -1)"
}

check_aws_credentials() {
    if ! aws sts get-caller-identity &> /dev/null; then
        log_error "AWS credentials not configured or expired"
        exit 1
    fi
    log_info "AWS credentials valid"
}
