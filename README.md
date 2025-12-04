# WWT Platform Engineering Lab

This repository is a hands-on lab designed to showcase platform engineering skills similar to those used at World Wide Technology:

- FastAPI microservice and Node.js worker
- RabbitMQ, MongoDB, PostgreSQL, Solr platform services
- Kubernetes/OpenShift-ready Helm chart
- Custom Kubernetes Operator (Python + Kopf)
- GitOps via ArgoCD (App-of-Apps pattern)
- Secure CI pipeline with GitHub Actions and Trivy
- Automation scripts and documentation

## How to Use

1. Run \`scripts/cluster-setup.sh\` to prep your cluster (Minikube, Kind, OpenShift Local, etc.).
2. Build and push Docker images for the FastAPI app and Node.js worker.
3. Install ArgoCD and apply \`gitops/app-of-apps.yaml\`.
4. Explore the Operator, Helm chart, and platform services.

This is an excellent portfolio project for platform/DevOps/SRE roles.

