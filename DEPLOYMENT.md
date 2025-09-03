# Deployment Guide

## 🚀 Deployment Strategy

### Branch Strategy
- **main**: Production environment
- **develop**: Staging environment
- **feature/***: Feature development

### Deployment Flow
1. **Staging**: Push to `develop` → Auto-deploy to staging
2. **Production**: PR from `develop` to `main` → Manual approval → Blue-green deployment

### First Deployment Steps

1. **Deploy Infrastructure**
```bash
./scripts/deploy.sh
```

2. **Push to Staging**
```bash
git checkout develop
git add .
git commit -m "feat: initial application deployment"
git push origin develop
```

3. **Deploy to Production**
```bash
# Create PR from develop to main
# After approval, merge will trigger production deployment
```

## 🔄 Blue-Green Deployment Process

1. **Blue Environment**: Current production (Target Group A)
2. **Green Environment**: New deployment (Target Group B)
3. **Traffic Switch**: Instant cutover via ALB listener
4. **Rollback**: Switch back to blue if issues detected

## 📊 Monitoring Deployment

- **GitHub Actions**: Check workflow status
- **AWS Console**: Monitor Auto Scaling Group refresh
- **CloudWatch**: Check application logs and metrics
- **ALB Health Checks**: Verify target health

## 🔧 Manual Operations

### Check Deployment Status
```bash
aws autoscaling describe-instance-refreshes --auto-scaling-group-name online-shop-asg
```

### Manual Rollback
```bash
# Switch back to previous target group
aws elbv2 modify-listener --listener-arn <listener-arn> --default-actions Type=forward,TargetGroupArn=<previous-tg-arn>
```