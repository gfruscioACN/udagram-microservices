#!/usr/bin/env bash
# Deletes all the AWS resources created by deploy.sh (run it from AWS CloudShell).
set -uo pipefail
REGION=us-east-1
CLUSTER=udagram
DB_ID=udagram-db
STATE="$HOME/.udagram.env"
export AWS_DEFAULT_REGION=$REGION
export PATH="$HOME/bin:$PATH"
[ -f "$STATE" ] && source "$STATE"

echo "==== Deleting EKS cluster (about 10-15 minutes) ===="
eksctl delete cluster --name "$CLUSTER" --region "$REGION" --wait

echo "==== Deleting RDS database ===="
aws rds delete-db-instance --db-instance-identifier "$DB_ID" --skip-final-snapshot --delete-automated-backups >/dev/null
aws rds wait db-instance-deleted --db-instance-identifier "$DB_ID"

echo "==== Deleting database security group ===="
VPC_ID=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
SG_ID=$(aws ec2 describe-security-groups --filters Name=group-name,Values=udagram-db-sg Name=vpc-id,Values="$VPC_ID" --query 'SecurityGroups[0].GroupId' --output text)
[ "$SG_ID" != "None" ] && aws ec2 delete-security-group --group-id "$SG_ID"

if [ -n "${AWS_BUCKET:-}" ]; then
  echo "==== Deleting S3 bucket $AWS_BUCKET ===="
  aws s3 rb "s3://$AWS_BUCKET" --force
fi
echo "==== Cleanup complete ===="
