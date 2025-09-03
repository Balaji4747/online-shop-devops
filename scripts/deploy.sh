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

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check if AWS CLI is installed
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI is not installed"
        exit 1
    fi
    
    # Check if Terraform is installed
    if ! command -v terraform &> /dev/null; then
        log_error "Terraform is not installed"
        exit 1
    fi
    
    # Check AWS credentials
    if ! aws sts get-caller-identity &> /dev/null; then
        log_error "AWS credentials not configured"
        exit 1
    fi
    
    # Check if SSH key exists
    if [ ! -f ~/.ssh/id_rsa.pub ]; then
        log_warn "SSH public key not found. Generating new key pair..."
        ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa -N ""
    fi
    
    log_info "Prerequisites check completed"
}

# Create ECR repository
create_ecr_repository() {
    log_info "Creating ECR repository..."
    
    if aws ecr describe-repositories --repository-names ${PROJECT_NAME}-app --region $AWS_REGION &> /dev/null; then
        log_info "ECR repository already exists"
    else
        aws ecr create-repository \
            --repository-name ${PROJECT_NAME}-app \
            --region $AWS_REGION \
            --image-scanning-configuration scanOnPush=true
        log_info "ECR repository created"
    fi
}

# Deploy infrastructure
deploy_infrastructure() {
    log_info "Deploying infrastructure with Terraform..."
    
    cd $TERRAFORM_DIR
    
    # Initialize Terraform
    terraform init
    
    # Plan deployment
    terraform plan -out=tfplan
    
    # Apply deployment
    terraform apply tfplan
    
    # Save outputs
    terraform output > ../outputs.txt
    
    cd ..
    
    log_info "Infrastructure deployment completed"
}

# Build and push Docker image
build_and_push_image() {
    log_info "Building and pushing Docker image..."
    
    # Get ECR login token
    aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $(aws sts get-caller-identity --query Account --output text).dkr.ecr.$AWS_REGION.amazonaws.com
    
    # Build image
    cd app
    docker build -t ${PROJECT_NAME}-app:latest .
    
    # Tag image
    ECR_URI=$(aws sts get-caller-identity --query Account --output text).dkr.ecr.$AWS_REGION.amazonaws.com/${PROJECT_NAME}-app
    docker tag ${PROJECT_NAME}-app:latest $ECR_URI:latest
    docker tag ${PROJECT_NAME}-app:latest $ECR_URI:$(git rev-parse --short HEAD)
    
    # Push image
    docker push $ECR_URI:latest
    docker push $ECR_URI:$(git rev-parse --short HEAD)
    
    cd ..
    
    log_info "Docker image built and pushed"
}

# Update Auto Scaling Group
update_asg() {
    log_info "Updating Auto Scaling Group..."
    
    # Trigger instance refresh for rolling deployment
    aws autoscaling start-instance-refresh \
        --auto-scaling-group-name ${PROJECT_NAME}-asg \
        --preferences MinHealthyPercentage=50,InstanceWarmup=300 \
        --region $AWS_REGION
    
    log_info "Instance refresh started"
}

# Wait for deployment
wait_for_deployment() {
    log_info "Waiting for deployment to complete..."
    
    # Get ALB DNS name
    ALB_DNS=$(aws elbv2 describe-load-balancers \
        --names ${PROJECT_NAME}-alb \
        --query 'LoadBalancers[0].DNSName' \
        --output text \
        --region $AWS_REGION)
    
    # Wait for health check
    for i in {1..20}; do
        if curl -f http://$ALB_DNS/health &> /dev/null; then
            log_info "Application is healthy!"
            echo "Application URL: http://$ALB_DNS"
            break
        fi
        log_info "Waiting for application to be ready... ($i/20)"
        sleep 30
    done
}

# Main deployment function
main() {
    log_info "Starting deployment of $PROJECT_NAME..."
    
    check_prerequisites
    create_ecr_repository
    deploy_infrastructure
    build_and_push_image
    update_asg
    wait_for_deployment
    
    log_info "Deployment completed successfully!"
    log_info "Check outputs.txt for important information"
}

# Run main function
main "$@"