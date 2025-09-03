#!/bin/bash

set -e

# Configuration
PROJECT_NAME="online-shop"
AWS_REGION="us-west-2"
TERRAFORM_DIR="./terraform"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Functions
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Confirm destruction
confirm_destruction() {
    log_warn "This will destroy ALL resources for the $PROJECT_NAME project!"
    log_warn "This action cannot be undone."
    
    read -p "Are you sure you want to continue? (type 'yes' to confirm): " confirmation
    
    if [ "$confirmation" != "yes" ]; then
        log_info "Destruction cancelled"
        exit 0
    fi
}

# Clean up ECR repository
cleanup_ecr() {
    log_info "Cleaning up ECR repository..."
    
    # Delete all images in repository
    aws ecr list-images \
        --repository-name ${PROJECT_NAME}-app \
        --region $AWS_REGION \
        --query 'imageIds[*]' \
        --output json | \
    jq '.[] | select(.imageTag != null) | {imageTag: .imageTag}' | \
    jq -s '.' | \
    aws ecr batch-delete-image \
        --repository-name ${PROJECT_NAME}-app \
        --region $AWS_REGION \
        --image-ids file:///dev/stdin || true
    
    # Delete repository
    aws ecr delete-repository \
        --repository-name ${PROJECT_NAME}-app \
        --region $AWS_REGION \
        --force || true
    
    log_info "ECR repository cleaned up"
}

# Destroy infrastructure
destroy_infrastructure() {
    log_info "Destroying infrastructure with Terraform..."
    
    cd $TERRAFORM_DIR
    
    # Destroy resources
    terraform destroy -auto-approve
    
    cd ..
    
    log_info "Infrastructure destroyed"
}

# Clean up local files
cleanup_local() {
    log_info "Cleaning up local files..."
    
    # Remove Terraform state files
    rm -f $TERRAFORM_DIR/terraform.tfstate*
    rm -f $TERRAFORM_DIR/tfplan
    rm -f $TERRAFORM_DIR/.terraform.lock.hcl
    rm -rf $TERRAFORM_DIR/.terraform
    
    # Remove outputs
    rm -f outputs.txt
    
    log_info "Local cleanup completed"
}

# Main destruction function
main() {
    log_info "Starting destruction of $PROJECT_NAME..."
    
    confirm_destruction
    cleanup_ecr
    destroy_infrastructure
    cleanup_local
    
    log_info "Destruction completed successfully!"
    log_warn "All resources have been removed and you will not be charged"
}

# Run main function
main "$@"