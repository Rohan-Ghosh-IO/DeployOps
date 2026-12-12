# Career Canvas — Amazon ECR Configuration

## Purpose

Amazon Elastic Container Registry (ECR) stores private Docker images used by the DeployOps EKS cluster.

## AWS Configuration

| Setting | Value |
|---|---|
| AWS Region | ap-south-1 |
| AWS Account ID | 240071959710 |
| Registry | Private |
| Encryption | AES-256 |
| Tag Mutability | Mutable |
| Image Scanning | Scan on push |

## ECR Repositories

### Backend

- Repository: `career-canvas-backend`
- URI: `240071959710.dkr.ecr.ap-south-1.amazonaws.com/career-canvas-backend`

### Frontend

- Repository: `career-canvas-frontend`
- URI: `240071959710.dkr.ecr.ap-south-1.amazonaws.com/career-canvas-frontend`

## Image Publishing Workflow

1. Build Docker images locally.
2. Authenticate Docker with Amazon ECR.
3. Tag images using the ECR repository URI.
4. Push images to ECR.
5. Reference ECR image URIs in Kubernetes Deployments.

## Why ECR?

EKS worker nodes need access to container images to create application containers. ECR provides private image storage integrated with AWS IAM.
