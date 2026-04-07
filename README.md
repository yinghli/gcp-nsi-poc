# Google Cloud Out-of-Band Network Security Integration PoC

This repository contains scripts to automate the setup and teardown of a Proof of Concept (PoC) for Google Cloud Out-of-Band Network Security Integration (Packet Mirroring) in a producer-consumer model.

This PoC demonstrates how to mirror traffic from a consumer VPC network to a producer VPC network where security inspection appliances (simulated by VMs in this PoC) are located.

## Architecture

The PoC sets up the following resources:

### Producer Environment
*   **VPC Network**: `producer-network` with MTU set to 1856 to accommodate GENEVE encapsulation overhead.
*   **Subnet**: `producer-subnet` (10.10.0.0/16).
*   **VM Instances**: `producer-instance-1` and `producer-instance-2` running Debian. They are configured to:
    *   Log incoming GENEVE encapsulated packets on port 6081.
    *   Serve a simple HTTP server on port 80 for health checks.
*   **Load Balancer**: Internal Passthrough Network Load Balancer configured as a mirroring collector.
*   **Mirroring Deployment Group** and **Mirroring Deployment**.

### Consumer Environment
*   **VPC Network**: `consumer-network`.
*   **Subnet**: `consumer-subnet` (10.11.0.0/16).
*   **Client VM**: `consumer-client-vm` to generate traffic.
*   **Server VM**: `consumer-server-vm` serving a simple HTTP server on port 8000.
*   **Mirroring Endpoint Group** and **Mirroring Endpoint Group Association**.
*   **Security Profile** and **Security Profile Group** (Organization-level resources).
*   **Firewall Mirroring Rule**: Configured to mirror ingress traffic to port 8000 on the consumer network.

## Prerequisites

*   A Google Cloud project with billing enabled.
*   Organization-level permissions to create Security Profiles (`roles/networksecurity.securityProfileAdmin`).
*   `gcloud` CLI installed and authenticated.

## Usage

### 1. Configuration

Open `setup_nsi_poc.sh` and `teardown_nsi_poc.sh` and update the following variables with your specific values:

```bash
PROJECT_ID="your-project-id"
ORG_ID="your-organization-id"
REGION="your-region"
ZONE="your-zone"
```

### 2. Setup

Run the setup script to create all resources:

```bash
./setup_nsi_poc.sh
```

### 3. Verification

To verify that traffic is being mirrored:

1.  **Generate Traffic**: SSH into the consumer client VM and send a request to the consumer server VM.
    ```bash
    gcloud compute ssh consumer-client-vm --tunnel-through-iap --zone=<YOUR_ZONE>
    curl -m 3 -s http://consumer-server-vm:8000/connection_test
    ```

2.  **Verify Mirroring**: SSH into one of the producer VMs and check the system logs for the mirrored traffic logged by `iptables`.
    ```bash
    gcloud compute ssh producer-instance-1 --tunnel-through-iap --zone=<YOUR_ZONE>
    cat /var/log/syslog | grep "NSI MIRRORING"
    ```
    *Note: You may need to check both `producer-instance-1` and `producer-instance-2` due to load balancing.*

### 4. Teardown

To delete all resources created by this PoC and avoid incurring charges:

```bash
./teardown_nsi_poc.sh
```
