#!/bin/bash

# Configuration variables
PROJECT_ID=""
ORG_ID=""
REGION=""
ZONE=""

echo "Setting up Out-of-Band Network Security Integration PoC..."
echo "Project ID: $PROJECT_ID"
echo "Org ID: $ORG_ID"
echo "Region: $REGION"
echo "Zone: $ZONE"

# -----------------------------------------------------------------------------
# 1. Enable APIs
# -----------------------------------------------------------------------------
echo "Enabling APIs..."
gcloud services enable compute.googleapis.com networksecurity.googleapis.com --project=$PROJECT_ID

# -----------------------------------------------------------------------------
# 2. Create Producer Resources
# -----------------------------------------------------------------------------
echo "Creating Producer Resources..."

# Create custom VPC network
gcloud compute networks create producer-network \
    --subnet-mode=custom \
    --mtu=1856 \
    --description="Producer VPC network" \
    --project=$PROJECT_ID

# Create subnet
gcloud compute networks subnets create producer-subnet \
    --network=producer-network \
    --region=$REGION \
    --range=10.10.0.0/16 \
    --project=$PROJECT_ID

# Create unmanaged instance group
gcloud compute instance-groups unmanaged create producer-instance-group \
    --zone=$ZONE \
    --project=$PROJECT_ID

# Create health check
gcloud compute health-checks create tcp producer-health-check \
    --region=$REGION \
    --port=80 \
    --project=$PROJECT_ID

# Create backend service
gcloud compute backend-services create producer-backend-service \
    --protocol=UDP \
    --region=$REGION \
    --health-checks=producer-health-check \
    --health-checks-region=$REGION \
    --load-balancing-scheme=INTERNAL \
    --project=$PROJECT_ID

# Create forwarding rule
gcloud compute forwarding-rules create producer-ilb-fr \
    --backend-service=producer-backend-service \
    --region=$REGION \
    --network=producer-network \
    --subnet=producer-subnet \
    --ip-protocol=UDP \
    --load-balancing-scheme=INTERNAL \
    --is-mirroring-collector \
    --ports=6081 \
    --project=$PROJECT_ID

# Get the IP address of the subnet's gateway.
GW_IP=$(gcloud compute networks subnets describe producer-subnet \
    --region=$REGION \
    --format="get(gatewayAddress)" \
    --project=$PROJECT_ID)

echo "Subnet Gateway IP: $GW_IP"

# Create producer VM instance
    cat << EOF > startup_producer.sh
#!/bin/bash
# Log incoming packets from the gateway IP and the GENEVE 6081 port.
sudo iptables -A INPUT -p udp -s \$GW_IP/32 --dport 6081 -j LOG --log-prefix "[NSI MIRRORING] "

# Spin up a simple server for health checks on port 80.
sudo nohup python3 -u -m http.server 80 &
EOF

# Create producer VM instance 1
gcloud compute instances create producer-instance-1 \
    --image-project=debian-cloud \
    --image-family=debian-11 \
    --machine-type=e2-micro \
    --zone=$ZONE \
    --network-interface="subnet=producer-subnet,no-address" \
    --metadata-from-file=startup-script=startup_producer.sh \
    --project=$PROJECT_ID

# Create producer VM instance 2
gcloud compute instances create producer-instance-2 \
    --image-project=debian-cloud \
    --image-family=debian-11 \
    --machine-type=e2-micro \
    --zone=$ZONE \
    --network-interface="subnet=producer-subnet,no-address" \
    --metadata-from-file=startup-script=startup_producer.sh \
    --project=$PROJECT_ID

# Add VMs to instance group
gcloud compute instance-groups unmanaged add-instances producer-instance-group \
    --instances=producer-instance-1,producer-instance-2 \
    --zone=$ZONE \
    --project=$PROJECT_ID

# Add instance group to backend service
gcloud compute backend-services add-backend producer-backend-service \
    --region=$REGION \
    --instance-group=producer-instance-group \
    --instance-group-zone=$ZONE \
    --project=$PROJECT_ID

# Create firewall policy
gcloud compute network-firewall-policies create producer-firewall-policy \
    --global \
    --project=$PROJECT_ID

# Associate firewall policy
gcloud compute network-firewall-policies associations create \
    --name=producer-firewall-policy-assoc \
    --firewall-policy=producer-firewall-policy \
    --global-firewall-policy \
    --network=producer-network \
    --project=$PROJECT_ID

# Create firewall rules
# Allow UDP GENEVE
gcloud compute network-firewall-policies rules create 100 \
    --firewall-policy=producer-firewall-policy \
    --global-firewall-policy \
    --action=allow \
    --direction=INGRESS \
    --layer4-configs=udp:6081 \
    --src-ip-ranges=$GW_IP/32 \
    --project=$PROJECT_ID

# Allow Health Checks
gcloud compute network-firewall-policies rules create 101 \
    --firewall-policy=producer-firewall-policy \
    --global-firewall-policy \
    --action=allow \
    --direction=INGRESS \
    --layer4-configs=tcp:80 \
    --src-ip-ranges=35.191.0.0/16,130.211.0.0/22 \
    --project=$PROJECT_ID

# Allow SSH via IAP
gcloud compute network-firewall-policies rules create 102 \
    --firewall-policy=producer-firewall-policy \
    --global-firewall-policy \
    --action=allow \
    --direction=INGRESS \
    --layer4-configs=tcp:22 \
    --src-ip-ranges=35.235.240.0/20 \
    --project=$PROJECT_ID

# Create Mirroring Deployment Group
gcloud network-security mirroring-deployment-groups create producer-deployment-group \
    --location=global \
    --network=projects/$PROJECT_ID/global/networks/producer-network \
    --no-async \
    --project=$PROJECT_ID

# Create Mirroring Deployment
gcloud network-security mirroring-deployments create producer-deployment \
    --location=$ZONE \
    --forwarding-rule=producer-ilb-fr \
    --forwarding-rule-location=$REGION \
    --mirroring-deployment-group=projects/$PROJECT_ID/locations/global/mirroringDeploymentGroups/producer-deployment-group \
    --no-async \
    --project=$PROJECT_ID

# -----------------------------------------------------------------------------
# 3. Create Consumer Resources
# -----------------------------------------------------------------------------
echo "Creating Consumer Resources..."

# Create custom VPC network
gcloud compute networks create consumer-network \
    --subnet-mode=custom \
    --description="Consumer VPC network" \
    --project=$PROJECT_ID

# Create subnet
gcloud compute networks subnets create consumer-subnet \
    --network=consumer-network \
    --region=$REGION \
    --range=10.11.0.0/16 \
    --project=$PROJECT_ID

# Create server VM
gcloud compute instances create consumer-server-vm \
    --image-project=debian-cloud \
    --image-family=debian-11 \
    --machine-type=e2-micro \
    --zone=$ZONE \
    --network-interface="subnet=consumer-subnet,no-address" \
    --metadata=startup-script="echo success > /tmp/connection_test && sudo nohup python3 -u -m http.server --directory /tmp 8000 &" \
    --project=$PROJECT_ID

# Create client VM
gcloud compute instances create consumer-client-vm \
    --image-project=debian-cloud \
    --image-family=debian-11 \
    --machine-type=e2-micro \
    --zone=$ZONE \
    --network-interface="subnet=consumer-subnet,no-address" \
    --project=$PROJECT_ID

# Create firewall policy
gcloud compute network-firewall-policies create consumer-firewall-policy \
    --global \
    --project=$PROJECT_ID

# Associate firewall policy
gcloud compute network-firewall-policies associations create \
    --name=consumer-firewall-policy-assoc \
    --firewall-policy=consumer-firewall-policy \
    --global-firewall-policy \
    --network=consumer-network \
    --project=$PROJECT_ID

# Create firewall rules
# Allow SSH via IAP
gcloud compute network-firewall-policies rules create 101 \
    --firewall-policy=consumer-firewall-policy \
    --global-firewall-policy \
    --action=allow \
    --direction=INGRESS \
    --layer4-configs=tcp:22 \
    --src-ip-ranges=35.235.240.0/20 \
    --project=$PROJECT_ID

# Allow traffic on port 8000
gcloud compute network-firewall-policies rules create 102 \
    --firewall-policy=consumer-firewall-policy \
    --global-firewall-policy \
    --action=allow \
    --direction=INGRESS \
    --layer4-configs=tcp:8000 \
    --src-ip-ranges=10.11.0.0/16 \
    --project=$PROJECT_ID

# Create Mirroring Endpoint Group
gcloud network-security mirroring-endpoint-groups create consumer-endpoint-group \
    --location=global \
    --mirroring-deployment-group=projects/$PROJECT_ID/locations/global/mirroringDeploymentGroups/producer-deployment-group \
    --no-async \
    --project=$PROJECT_ID

# Create Mirroring Endpoint Group Association
gcloud network-security mirroring-endpoint-group-associations create consumer-endpoint-group-association \
    --location=global \
    --mirroring-endpoint-group=projects/$PROJECT_ID/locations/global/mirroringEndpointGroups/consumer-endpoint-group \
    --network=consumer-network \
    --no-async \
    --project=$PROJECT_ID

# Create Security Profile (Requires Org level permissions)
gcloud network-security security-profiles custom-mirroring create consumer-security-profile \
    --location=global \
    --organization=$ORG_ID \
    --mirroring-endpoint-group=projects/$PROJECT_ID/locations/global/mirroringEndpointGroups/consumer-endpoint-group \
    --billing-project=$PROJECT_ID \
    --no-async

# Create Security Profile Group
gcloud network-security security-profile-groups create consumer-security-profile-group \
    --location=global \
    --organization=$ORG_ID \
    --custom-mirroring-profile=organizations/$ORG_ID/locations/global/securityProfiles/consumer-security-profile \
    --billing-project=$PROJECT_ID \
    --no-async

# Create Mirroring Rule
gcloud compute network-firewall-policies mirroring-rules create 100 \
    --firewall-policy=consumer-firewall-policy \
    --global-firewall-policy \
    --action=mirror \
    --security-profile-group=organizations/$ORG_ID/locations/global/securityProfileGroups/consumer-security-profile-group \
    --direction=INGRESS \
    --layer4-configs=tcp:8000 \
    --src-ip-ranges=10.11.0.0/16 \
    --project=$PROJECT_ID

echo "PoC setup complete."
echo "To test the connection:"
echo "1. SSH into client VM: gcloud compute ssh consumer-client-vm --tunnel-through-iap --zone=$ZONE"
echo "2. Run: curl -m 3 -s http://consumer-server-vm:8000/connection_test"
echo "3. SSH into producer instance: gcloud compute ssh producer-instance --tunnel-through-iap --zone=$ZONE"
echo "4. Run: cat /var/log/syslog | grep 'NSI MIRRORING'"
