# 🚀 Complete Commands Guide: Strimzi to Confluent Platform Cluster Link

## Overview
This guide provides **every single command** you need to run to set up a cluster link between Strimzi Kafka (Kubernetes) and Confluent Platform (Ansible-deployed). No scripts, no automation - just copy and paste the commands.

## 🏗️ Architecture
```
Strimzi Kafka (K8s) ←→ Cluster Link ←→ Confluent Platform (Ansible)
     Port 9094              ACTIVE              Port 9092
```

## 📋 Prerequisites Checklist

Before starting, ensure you have:

- ✅ **Strimzi Kafka cluster** running on Kubernetes with topics created
- ✅ **Confluent Platform** deployed via Ansible and accessible
- ✅ **kubectl** configured for your Strimzi cluster
- ✅ **SSH access** to your Confluent Platform host
- ✅ **Network connectivity** between the two environments

## 🔧 Phase 1: Configure Strimzi External Access

### Step 1.1: Check Current Strimzi Configuration
```bash
# Check if external listener already exists
kubectl get kafka my-cluster -n kafka -o jsonpath='{.spec.kafka.listeners[?(@.name=="external")]}'
```

**Expected Output:** Either shows external listener config or empty result

### Step 1.2: Add External LoadBalancer Listener
```bash
# Apply the LoadBalancer patch
kubectl patch kafka my-cluster -n kafka \
  --patch-file CONFIGURATION_FILES/strimzi-loadbalancer-patch.yaml \
  --type merge
```

**Expected Output:** `kafka.kafka.strimzi.io/my-cluster patched`

### Step 1.3: Wait for Strimzi Cluster to be Ready
```bash
# Wait for cluster to be ready (this may take 2-5 minutes)
kubectl wait kafka/my-cluster --for=condition=Ready --timeout=300s -n kafka
```

**Expected Output:** `kafka.kafka.strimzi.io/my-cluster condition met`

### Step 1.4: Check LoadBalancer Status
```bash
# Check if LoadBalancer is provisioning
kubectl get svc -n kafka my-cluster-kafka-external-bootstrap
```

**Expected Output:** 
```
NAME                                    TYPE           CLUSTER-IP      EXTERNAL-IP     PORT(S)                      AGE
my-cluster-kafka-external-bootstrap     LoadBalancer   10.96.123.45   <pending>       9094:30094/TCP               1m
```

**Note:** EXTERNAL-IP will show `<pending>` initially

### Step 1.5: Wait for LoadBalancer to Get External IP
```bash
# Keep checking until you get an external IP (this may take 5-10 minutes)
while true; do
  EXTERNAL_IP=$(kubectl get svc my-cluster-kafka-external-bootstrap -n kafka \
    -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null)
  
  if [[ -n "${EXTERNAL_IP}" ]]; then
    echo "✅ LoadBalancer ready! External IP: ${EXTERNAL_IP}"
    break
  fi
  
  echo "⏳ LoadBalancer still provisioning, waiting 30 seconds..."
  sleep 30
done
```

**Expected Output:** `✅ LoadBalancer ready! External IP: 34.31.24.78`

### Step 1.6: Verify External Endpoint
```bash
# Save the external endpoint for later use
EXTERNAL_IP=$(kubectl get svc my-cluster-kafka-external-bootstrap -n kafka \
  -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
EXTERNAL_PORT=9094
STRIMZI_ENDPOINT="${EXTERNAL_IP}:${EXTERNAL_PORT}"

echo "Strimzi external endpoint: ${STRIMZI_ENDPOINT}"
```

**Expected Output:** `Strimzi external endpoint: 34.31.24.78:9094`

### Step 1.7: Get Strimzi Cluster ID
```bash
# Get the cluster ID needed for the cluster link
STRIMZI_CLUSTER_ID=$(kubectl get kafka my-cluster -n kafka \
  -o jsonpath='{.status.clusterId}')

echo "Strimzi cluster ID: ${STRIMZI_CLUSTER_ID}"
```

**Expected Output:** `Strimzi cluster ID: bsZhVlqpRPCgyaCs6qL1Cw`

## 🔧 Phase 2: Configure Confluent Platform Cluster Link

### Step 2.1: SSH to Confluent Platform Host
```bash
# Replace with your actual host and key
ssh -i ~/.ssh/your-key ec2-user@your-cp-host-ip
```

**Expected Output:** You should be logged into the Confluent Platform host

### Step 2.2: Create Cluster Link Configuration File
```bash
# Create the cluster link properties file (replace EXTERNAL_IP with your actual IP)
cat > ~/cluster-link.properties << 'EOF'
bootstrap.servers=34.31.24.78:9094
security.protocol=PLAINTEXT
replication.factor=3
min.insync.replicas=2
password.encoder.secret=my-secret-key-123
auto.create.mirror.topics.enable=true
auto.create.mirror.topics.filters=[{"name":"sample-topic-1","patternType":"LITERAL"},{"name":"sample-topic-2","patternType":"LITERAL"},{"name":"sample-topic-3","patternType":"LITERAL"}]
EOF

# Verify the file was created
cat ~/cluster-link.properties
```

**Expected Output:** Shows the configuration file contents

### Step 2.3: Create the Cluster Link
```bash
# Create the cluster link (replace CLUSTER_ID with your actual Strimzi cluster ID)
kafka-cluster-links \
  --bootstrap-server localhost:9092 \
  --create \
  --link strimzi-to-cp-link \
  --cluster-id bsZhVlqpRPCgyaCs6qL1Cw \
  --config-file ~/cluster-link.properties
```

**Expected Output:** `Created cluster link strimzi-to-cp-link.`

**If you get an error:** Check the troubleshooting section below

### Step 2.4: Verify Cluster Link Status
```bash
# Check if the cluster link is active
kafka-cluster-links \
  --bootstrap-server localhost:9092 \
  --list --include-topics
```

**Expected Output:**
```
Link name: 'strimzi-to-cp-link', link ID: 'abc123def456', 
remote cluster ID: 'bsZhVlqpRPCgyaCs6qL1Cw', 
local cluster ID: 'xyz789uvw012', remote cluster available: 'true', 
link state: 'ACTIVE', topics: []
```

**Key Points:**
- `link state` should be `'ACTIVE'`
- `remote cluster available` should be `'true'`

## 🔧 Phase 3: Create Mirror Topics

### Step 3.1: Create Mirror Topic for sample-topic-1
```bash
kafka-mirrors \
  --bootstrap-server localhost:9092 \
  --create \
  --link strimzi-to-cp-link \
  --mirror-topic sample-topic-1 \
  --source-topic sample-topic-1
```

**Expected Output:** `Created topic sample-topic-1.`

### Step 3.2: Create Mirror Topic for sample-topic-2
```bash
kafka-mirrors \
  --bootstrap-server localhost:9092 \
  --create \
  --link strimzi-to-cp-link \
  --mirror-topic sample-topic-2 \
  --source-topic sample-topic-2
```

**Expected Output:** `Created topic sample-topic-2.`

### Step 3.3: Create Mirror Topic for sample-topic-3
```bash
kafka-mirrors \
  --bootstrap-server localhost:9092 \
  --create \
  --link strimzi-to-cp-link \
  --mirror-topic sample-topic-3 \
  --source-topic sample-topic-3
```

**Expected Output:** `Created topic sample-topic-3.`

### Step 3.4: Verify Mirror Topics
```bash
# List all mirror topics
kafka-mirrors \
  --bootstrap-server localhost:9092 \
  --list --link strimzi-to-cp-link
```

**Expected Output:**
```
sample-topic-1
sample-topic-2
sample-topic-3
```

### Step 3.5: Verify Topics Exist in Confluent Platform
```bash
# Check if topics exist as regular topics
kafka-topics \
  --bootstrap-server localhost:9092 \
  --list | grep sample-topic
```

**Expected Output:**
```
sample-topic-1
sample-topic-2
sample-topic-3
```

## 🔧 Phase 4: Test Data Replication

### Step 4.1: Add Test Data to Strimzi (from your local machine)
```bash
# Open a new terminal on your local machine
kubectl run kafka-producer-test \
  --image=confluentinc/cp-kafka:7.7.2 \
  -n kafka \
  --rm -it -- \
  bash -c "
    echo 'Test message 1: Hello from Strimzi at $(date)' | kafka-console-producer \
      --bootstrap-server my-cluster-kafka-bootstrap.kafka.svc.cluster.local:9092 \
      --topic sample-topic-1
    
    echo 'Test message 2: Testing cluster link replication' | kafka-console-producer \
      --bootstrap-server my-cluster-kafka-bootstrap.kafka.svc.cluster.local:9092 \
      --topic sample-topic-1
    
    echo 'Test message 3: End of test batch' | kafka-console-producer \
      --bootstrap-server my-cluster-kafka-bootstrap.kafka.svc.cluster.local:9092 \
      --topic sample-topic-1
  "
```

**Expected Output:** Messages sent successfully

### Step 4.2: Verify Data in Confluent Platform
```bash
# Back on your Confluent Platform host
kafka-console-consumer \
  --bootstrap-server localhost:9092 \
  --topic sample-topic-1 \
  --from-beginning \
  --max-messages 5
```

**Expected Output:**
```
Test message 1: Hello from Strimzi at [timestamp]
Test message 2: Testing cluster link replication
Test message 3: End of test batch
Processed a total of 3 messages
```

## 🔧 Phase 5: Monitoring and Verification

### Step 5.1: Check Cluster Link Health
```bash
# Get detailed cluster link information
kafka-cluster-links \
  --bootstrap-server localhost:9092 \
  --describe --link strimzi-to-cp-link
```

**Expected Output:** Detailed information about the cluster link

### Step 5.2: Check Message Counts
```bash
# Check message counts in Confluent Platform
kafka-run-class kafka.tools.GetOffsetShell \
  --bootstrap-server localhost:9092 \
  --topic sample-topic-1 \
  --time -1
```

**Expected Output:** `sample-topic-1:0:3` (showing 3 messages in partition 0)

### Step 5.3: Monitor Real-time Replication
```bash
# Start a consumer to watch for new messages
kafka-console-consumer \
  --bootstrap-server localhost:9092 \
  --topic sample-topic-1 \
  --property print.timestamp=true
```

**Keep this running and send new messages from Strimzi to see real-time replication**

## 🚨 Troubleshooting Common Issues

### Issue 1: Cluster Link Creation Fails
**Error:** `No resolvable bootstrap urls given in bootstrap.servers`

**Solution:**
```bash
# 1. Verify Strimzi external endpoint
kubectl get svc my-cluster-kafka-external-bootstrap -n kafka

# 2. Test connectivity from Confluent Platform host
telnet 34.31.24.78 9094

# 3. Use minimal configuration
cat > ~/cluster-link-minimal.properties << 'EOF'
bootstrap.servers=34.31.24.78:9094
security.protocol=PLAINTEXT
EOF

# 4. Try creating cluster link with minimal config
kafka-cluster-links \
  --bootstrap-server localhost:9092 \
  --create \
  --link strimzi-to-cp-link \
  --cluster-id YOUR_CLUSTER_ID \
  --config-file ~/cluster-link-minimal.properties
```

### Issue 2: Password Encoder Secret Error
**Error:** `password.encoder.secret must be configured`

**Solution:**
```bash
# Add password encoder secret to your config
echo "password.encoder.secret=my-secret-key-123" >> ~/cluster-link.properties

# Recreate the cluster link
kafka-cluster-links \
  --bootstrap-server localhost:9092 \
  --delete --link strimzi-to-cp-link

kafka-cluster-links \
  --bootstrap-server localhost:9092 \
  --create \
  --link strimzi-to-cp-link \
  --cluster-id YOUR_CLUSTER_ID \
  --config-file ~/cluster-link.properties
```

### Issue 3: Mirror Topics Not Created
**Error:** No mirror topics listed

**Solution:**
```bash
# 1. Verify cluster link is active
kafka-cluster-links --bootstrap-server localhost:9092 --list

# 2. Create mirror topics manually (as shown in Phase 3)
# 3. Check if source topics exist in Strimzi
```

### Issue 4: Data Not Replicating
**Error:** Mirror topics exist but no data

**Solution:**
```bash
# 1. Check mirror topic status
kafka-mirrors --bootstrap-server localhost:9092 --list --link strimzi-to-cp-link

# 2. Verify cluster link health
kafka-cluster-links --bootstrap-server localhost:9092 --describe --link strimzi-to-cp-link

# 3. Test connectivity
telnet 34.31.24.78 9094
```

## 🧹 Cleanup Commands

### Remove Mirror Topics
```bash
# Delete mirror topics
kafka-topics --bootstrap-server localhost:9092 --delete --topic sample-topic-1
kafka-topics --bootstrap-server localhost:9092 --delete --topic sample-topic-2
kafka-topics --bootstrap-server localhost:9092 --delete --topic sample-topic-3
```

### Remove Cluster Link
```bash
# Delete the cluster link
kafka-cluster-links \
  --bootstrap-server localhost:9092 \
  --delete --link strimzi-to-cp-link
```

### Remove Strimzi External Listener
```bash
# From your local machine with kubectl access
kubectl patch kafka my-cluster -n kafka --type merge -p '
spec:
  kafka:
    listeners:
    - name: plain
      port: 9092
      tls: false
      type: internal
    - name: tls
      port: 9093
      tls: true
      type: internal
'
```

## 📊 Verification Checklist

After completing all steps, verify:

- ✅ **Strimzi LoadBalancer**: External IP accessible on port 9094
- ✅ **Cluster Link**: Status shows `ACTIVE` and `remote cluster available: true`
- ✅ **Mirror Topics**: All three topics listed in mirror topics
- ✅ **Topics in CP**: Sample topics exist in Confluent Platform
- ✅ **Data Replication**: Messages sent to Strimzi appear in CP
- ✅ **Real-time Sync**: New messages replicate within seconds

## 🎯 Success Indicators

**Your cluster link is working when:**
- `kafka-cluster-links --list` shows `link state: 'ACTIVE'`
- `kafka-mirrors --list` shows all three sample topics
- `kafka-topics --list` shows sample topics in Confluent Platform
- Data flows from Strimzi to Confluent Platform in real-time

## 🔗 Useful Commands Reference

### Check Status
```bash
# Cluster link status
kafka-cluster-links --bootstrap-server localhost:9092 --list --include-topics

# Mirror topics
kafka-mirrors --bootstrap-server localhost:9092 --list --link strimzi-to-cp-link

# Topics in CP
kafka-topics --bootstrap-server localhost:9092 --list | grep sample-topic
```

### Monitor Data
```bash
# Consume messages
kafka-console-consumer --bootstrap-server localhost:9092 --topic sample-topic-1 --from-beginning

# Check message counts
kafka-run-class kafka.tools.GetOffsetShell --bootstrap-server localhost:9092 --topic sample-topic-1 --time -1
```

### Test Connectivity
```bash
# Test from CP to Strimzi
telnet 34.31.24.78 9094

# Check Strimzi from local machine
kubectl get svc -n kafka my-cluster-kafka-external-bootstrap
```

---

**That's it! Follow these commands step by step and you'll have a working cluster link! 🚀**

**No scripts, no automation - just copy, paste, and run!**
