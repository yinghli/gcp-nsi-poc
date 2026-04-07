#!/bin/bash

# Configuration variables
PROJECT_ID=""
ORG_ID=""
REGION=""
ZONE=""

echo "Tearing down Out-of-Band Network Security Integration PoC..."
echo "Project ID: $PROJECT_ID"
echo "Org ID: $ORG_ID"
echo "Region: $REGION"
echo "Zone: $ZONE"

# -----------------------------------------------------------------------------
# 1. Delete Consumer Resources
# -----------------------------------------------------------------------------
echo "Deleting Consumer Resources..."

# Delete Mirroring Rule
gcloud compute network-firewall-policies mirroring-rules delete 100 \
    --firewall-policy=consumer-firewall-policy \
    --global-firewall-policy \
    --project=$PROJECT_ID \
    --quiet

# Delete Security Profile Group
gcloud network-security security-profile-groups delete consumer-security-profile-group \
    --location=global \
    --organization=$ORG_ID \
    --billing-project=$PROJECT_ID \
    --quiet

# Delete Security Profile
gcloud network-security security-profiles custom-mirroring delete consumer-security-profile \
    --location=global \
    --organization=$ORG_ID \
    --billing-project=$PROJECT_ID \
    --quiet

# Delete Mirroring Endpoint Group Association
gcloud network-security mirroring-endpoint-group-associations delete consumer-endpoint-group-association \
    --location=global \
    --no-async \
    --project=$PROJECT_ID \
    --quiet

# Delete Mirroring Endpoint Group
gcloud network-security mirroring-endpoint-groups delete consumer-endpoint-group \
    --location=global \
    --no-async \
    --project=$PROJECT_ID \
    --quiet

# Remove Consumer Firewall Policy Association
gcloud compute network-firewall-policies associations delete \
    --name=consumer-firewall-policy-assoc \
    --firewall-policy=consumer-firewall-policy \
    --global-firewall-policy \
    --project=$PROJECT_ID \
    --quiet

# Delete Consumer Firewall Policy
gcloud compute network-firewall-policies delete consumer-firewall-policy \
    --global \
    --project=$PROJECT_ID \
    --quiet

# Delete Consumer VMs
gcloud compute instances delete consumer-client-vm \
    --zone=$ZONE \
    --project=$PROJECT_ID \
    --quiet

gcloud compute instances delete consumer-server-vm \
    --zone=$ZONE \
    --project=$PROJECT_ID \
    --quiet

# Delete Consumer Subnet
gcloud compute networks subnets delete consumer-subnet \
    --region=$REGION \
    --project=$PROJECT_ID \
    --quiet

# Delete Consumer VPC
gcloud compute networks delete consumer-network \
    --project=$PROJECT_ID \
    --quiet

# -----------------------------------------------------------------------------
# 2. Delete Producer Resources
# -----------------------------------------------------------------------------
echo "Deleting Producer Resources..."

# Delete Mirroring Deployment
gcloud network-security mirroring-deployments delete producer-deployment \
    --location=$ZONE \
    --no-async \
    --project=$PROJECT_ID \
    --quiet

# Delete Mirroring Deployment Group
gcloud network-security mirroring-deployment-groups delete producer-deployment-group \
    --location=global \
    --no-async \
    --project=$PROJECT_ID \
    --quiet

# Remove Producer Firewall Policy Association
gcloud compute network-firewall-policies associations delete \
    --name=producer-firewall-policy-assoc \
    --firewall-policy=producer-firewall-policy \
    --global-firewall-policy \
    --project=$PROJECT_ID \
    --quiet

# Delete Producer Firewall Policy
gcloud compute network-firewall-policies delete producer-firewall-policy \
    --global \
    --project=$PROJECT_ID \
    --quiet

# Delete Producer VMs
gcloud compute instances delete producer-instance-1 \
    --zone=$ZONE \
    --project=$PROJECT_ID \
    --quiet

gcloud compute instances delete producer-instance-2 \
    --zone=$ZONE \
    --project=$PROJECT_ID \
    --quiet

# Delete Forwarding Rule
gcloud compute forwarding-rules delete producer-ilb-fr \
    --region=$REGION \
    --project=$PROJECT_ID \
    --quiet

# Delete Backend Service
gcloud compute backend-services delete producer-backend-service \
    --region=$REGION \
    --project=$PROJECT_ID \
    --quiet

# Delete Health Check
gcloud compute health-checks delete producer-health-check \
    --region=$REGION \
    --project=$PROJECT_ID \
    --quiet

# Delete Producer Instance Group
gcloud compute instance-groups unmanaged delete producer-instance-group \
    --zone=$ZONE \
    --project=$PROJECT_ID \
    --quiet

# Delete Producer Subnet
gcloud compute networks subnets delete producer-subnet \
    --region=$REGION \
    --project=$PROJECT_ID \
    --quiet

# Delete Producer VPC
gcloud compute networks delete producer-network \
    --project=$PROJECT_ID \
    --quiet

echo "Teardown complete."
