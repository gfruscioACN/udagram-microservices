#!/usr/bin/env bash
# Creates the AWS resources (S3 bucket, RDS PostgreSQL, EKS cluster) and deploys Udagram.
# Run it from AWS CloudShell (us-east-1), from the repository root:
#     bash udagram-deployment/deploy.sh
# It can be run again safely: existing resources are reused.
set -euo pipefail

REGION=us-east-1
CLUSTER=udagram
NODEGROUP=udagram-nodes
DB_ID=udagram-db
DIR="$(cd "$(dirname "$0")" && pwd)"
STATE="$HOME/.udagram.env"   # generated secrets, kept OUTSIDE the git repository

export AWS_DEFAULT_REGION=$REGION
export PATH="$HOME/bin:$PATH"
step () { echo; echo "==== $* ===="; }

# ---------------------------------------------------------------- 0. secrets
if [ ! -f "$STATE" ]; then
  {
    echo "DB_PASSWORD=$(openssl rand -hex 16)"
    echo "JWT_SECRET=$(openssl rand -hex 32)"
    echo "AWS_BUCKET=udagram-$(openssl rand -hex 4)"
  } > "$STATE"
  chmod 600 "$STATE"
fi
# shellcheck disable=SC1090
source "$STATE"

# ---------------------------------------------------------------- 1. tools
step "Checking tools (eksctl, kubectl)"
mkdir -p "$HOME/bin"
if ! command -v eksctl >/dev/null 2>&1; then
  curl -sL "https://github.com/eksctl-io/eksctl/releases/latest/download/eksctl_Linux_amd64.tar.gz" | tar xz -C "$HOME/bin"
fi
if ! command -v kubectl >/dev/null 2>&1; then
  curl -sLo "$HOME/bin/kubectl" "https://dl.k8s.io/release/$(curl -sL https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
  chmod +x "$HOME/bin/kubectl"
fi
eksctl version
kubectl version --client

# ---------------------------------------------------------------- 2. S3 bucket
step "S3 bucket $AWS_BUCKET"
aws s3api head-bucket --bucket "$AWS_BUCKET" 2>/dev/null || aws s3 mb "s3://$AWS_BUCKET"

# ---------------------------------------------------------------- 3. RDS (runs in background)
step "RDS PostgreSQL database $DB_ID"
if ! aws rds describe-db-instances --db-instance-identifier "$DB_ID" >/dev/null 2>&1; then
  VPC_ID=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
  SG_ID=$(aws ec2 describe-security-groups --filters Name=group-name,Values=udagram-db-sg Name=vpc-id,Values="$VPC_ID" --query 'SecurityGroups[0].GroupId' --output text)
  if [ "$SG_ID" = "None" ]; then
    SG_ID=$(aws ec2 create-security-group --group-name udagram-db-sg --description "Udagram PostgreSQL" --vpc-id "$VPC_ID" --query GroupId --output text)
    aws ec2 authorize-security-group-ingress --group-id "$SG_ID" --protocol tcp --port 5432 --cidr 0.0.0.0/0 >/dev/null
  fi
  aws rds create-db-instance \
    --db-instance-identifier "$DB_ID" \
    --engine postgres \
    --db-instance-class db.t3.micro \
    --allocated-storage 20 \
    --master-username postgres \
    --master-user-password "$DB_PASSWORD" \
    --vpc-security-group-ids "$SG_ID" \
    --publicly-accessible \
    --backup-retention-period 0 \
    --no-multi-az >/dev/null
  echo "Database creation started (it continues in background)."
else
  echo "Database already exists."
fi

# ---------------------------------------------------------------- 4. EKS cluster (~20 min)
step "EKS cluster $CLUSTER (this takes about 20 minutes)"
if ! eksctl get cluster --name "$CLUSTER" --region "$REGION" >/dev/null 2>&1; then
  eksctl create cluster \
    --name "$CLUSTER" --region "$REGION" \
    --nodegroup-name "$NODEGROUP" --managed \
    --node-type t3.medium --nodes 2 --nodes-min 2 --nodes-max 3
else
  echo "Cluster already exists, waiting until it is active..."
  aws eks wait cluster-active --name "$CLUSTER"
  if ! eksctl get nodegroup --cluster "$CLUSTER" --region "$REGION" 2>/dev/null | grep -q "$NODEGROUP"; then
    eksctl create nodegroup --cluster "$CLUSTER" --region "$REGION" \
      --name "$NODEGROUP" --managed \
      --node-type t3.medium --nodes 2 --nodes-min 2 --nodes-max 3
  fi
fi
aws eks update-kubeconfig --name "$CLUSTER" --region "$REGION"
kubectl get nodes

# ---------------------------------------------------------------- 5. wait for the database
step "Waiting for the database to be available"
aws rds wait db-instance-available --db-instance-identifier "$DB_ID"
DB_HOST=$(aws rds describe-db-instances --db-instance-identifier "$DB_ID" --query 'DBInstances[0].Endpoint.Address' --output text)
echo "Database endpoint: $DB_HOST"

# ---------------------------------------------------------------- 6. config + secrets
step "ConfigMap and Secret"
sed -e "s|__POSTGRES_HOST__|$DB_HOST|" -e "s|__AWS_BUCKET__|$AWS_BUCKET|" "$DIR/env-configmap.yaml" | kubectl apply -f -
kubectl create secret generic env-secret \
  --from-literal=POSTGRES_USERNAME=postgres \
  --from-literal=POSTGRES_PASSWORD="$DB_PASSWORD" \
  --from-literal=JWT_SECRET="$JWT_SECRET" \
  --dry-run=client -o yaml | kubectl apply -f -

# ---------------------------------------------------------------- 7. metrics-server (for the HPA)
step "metrics-server"
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

# ---------------------------------------------------------------- 8. deploy the application
step "Deploying services, deployments and autoscalers"
for f in backend-feed backend-user frontend reverseproxy; do
  kubectl apply -f "$DIR/$f-service.yaml"
done
for f in backend-feed backend-user frontend reverseproxy; do
  kubectl apply -f "$DIR/$f-deployment.yaml"
done
kubectl apply -f "$DIR/hpa.yaml"
for d in backend-feed backend-user frontend reverseproxy; do
  kubectl rollout status deployment/$d --timeout=600s
done

# ---------------------------------------------------------------- 9. generate some user activity
step "Calling the API through the reverse proxy (user activity for the logs)"
kubectl port-forward svc/reverseproxy 8080:80 >/dev/null 2>&1 &
PF_PID=$!
sleep 6
EMAIL="tester$(date +%s)@udagram.com"
for i in 1 2 3; do
  curl -s -o /dev/null -w "GET  /api/v0/feed              -> %{http_code}\n" http://localhost:8080/api/v0/feed || true
done
curl -s -o /dev/null -w "POST /api/v0/users/auth        -> %{http_code}\n" -X POST http://localhost:8080/api/v0/users/auth \
  -H "Content-Type: application/json" -d "{\"email\":\"$EMAIL\",\"password\":\"Udagram123!\"}" || true
for i in 1 2 3; do
  curl -s -o /dev/null -w "POST /api/v0/users/auth/login  -> %{http_code}\n" -X POST http://localhost:8080/api/v0/users/auth/login \
    -H "Content-Type: application/json" -d "{\"email\":\"$EMAIL\",\"password\":\"Udagram123!\"}" || true
done
kill $PF_PID 2>/dev/null || true

# ---------------------------------------------------------------- 10. summary
LB=$(kubectl get svc reverseproxy -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' || true)
step "DONE"
echo "Application URL (may need a few minutes to become reachable): http://$LB"
echo
echo "Commands for the screenshots:"
echo "  kubectl get pods"
echo "  kubectl describe services"
echo "  kubectl describe hpa"
echo "  kubectl logs <backend-user pod name>"
