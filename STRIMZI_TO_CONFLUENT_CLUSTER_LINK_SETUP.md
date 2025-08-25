# Strimzi to Confluent Platform Cluster Link Setup Guide

## Overview
This guide provides step-by-step instructions for setting up a cluster link between a Strimzi-managed Apache Kafka cluster and Confluent Platform running on Confluent for Kubernetes (CFK).

## Prerequisites

### 1. Required Tools
- `kubectl` configured and working
- Access to create and manage namespaces
- Kubernetes cluster with sufficient resources (min 4GB RAM, 2 CPUs recommended)

### 2. Strimzi Kafka Cluster
- Strimzi cluster operator installed and running
- Kafka cluster deployed using the single-node example
- Topics created and ready for replication

### 3. Confluent Platform on CFK
- Confluent for Kubernetes (CFK) operator installed
- Confluent Platform cluster deployed using KRaft mode
- Kafka REST API accessible

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    Cluster Link Architecture                    │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  ┌─────────────────┐                    ┌─────────────────────┐ │
│  │   Strimzi       │                    │   Confluent         │ │
│  │   Kafka         │◄───Cluster Link────│   Platform          │ │
│  │   Cluster       │                    │   (CFK)             │ │
│  │                 │                    │                     │ │
│  │ • sample-topic-1│                    │ • Replicated topics │ │
│  │ • sample-topic-2│                    │ • Mirror topics     │ │
│  │ • sample-topic-3│                    │ • Data sync         │ │
│  └─────────────────┘                    └─────────────────────┘ │
│                                                                 │
└─────────────────────────────────────────────────────────────────┘
```

## Installation Steps

### Step 1: Install Strimzi Kafka Cluster

#### 1.1 Create Kafka Namespace
```bash
kubectl create namespace kafka
```

#### 1.2 Install Strimzi Cluster Operator
Install the Strimzi cluster operator using the official installation files:

```bash
kubectl create -f 'https://strimzi.io/install/latest?namespace=kafka' -n kafka
```

**Note**: The `namespace=kafka` parameter updates the default namespace from `myproject` to `kafka` in the downloaded files.

#### 1.3 Verify Strimzi Operator Installation
```bash
# Watch the operator deployment
kubectl get pod -n kafka --watch

# Check operator logs
kubectl logs deployment/strimzi-cluster-operator -n kafka -f
```

Wait until the operator pod shows `Running` status.

#### 1.4 Deploy Single-Node Kafka Cluster
Deploy a single-node Apache Kafka cluster using the official example:

```bash
kubectl apply -f https://strimzi.io/examples/latest/kafka/kafka-single-node.yaml -n kafka
```

#### 1.5 Wait for Kafka Cluster to be Ready
```bash
kubectl wait kafka/my-cluster --for=condition=Ready --timeout=300s -n kafka
```

**Note**: This might timeout on slow connections. You can run it again if needed.

#### 1.6 Verify Kafka Cluster Status
```bash
# Check Kafka cluster status
kubectl get kafka -n kafka

# Check Kafka pods
kubectl get pods -n kafka

# Check Kafka services
kubectl get svc -n kafka
```

### Step 2: Install Confluent Platform on CFK

#### 2.1 Clone the Confluent Kubernetes Examples Repository
```bash
git clone https://github.com/confluentinc/confluent-kubernetes-examples.git
cd confluent-kubernetes-examples/quickstart-deploy/kraft-quickstart
```

#### 2.2 Create Confluent Namespace
```bash
kubectl create namespace confluent
```

#### 2.3 Deploy Confluent Platform Using KRaft Quickstart
Follow the [Confluent KRaft Quickstart](https://github.com/confluentinc/confluent-kubernetes-examples/blob/master/quickstart-deploy/kraft-quickstart) guide:

```bash
# Apply the Confluent Platform configuration
kubectl apply -f confluent-platform.yaml

# Wait for Confluent Platform to be ready
kubectl wait --for=condition=ready pod -l app=kafka -n confluent --timeout=300s
```

#### 2.4 Verify Confluent Platform Installation
```bash
# Check Confluent Platform components
kubectl get pods -n confluent

# Check Confluent services
kubectl get svc -n confluent

# Verify Kafka REST API accessibility
kubectl get svc -n confluent | grep kafka
```

#### 2.5 Test Confluent Platform Connectivity
```bash
# Test basic connectivity to Kafka
kubectl run kafka-test --image=confluentinc/cp-kafka:7.9.1 -n confluent --rm -it -- \
  bash -c "kafka-topics --bootstrap-server kafka.confluent.svc.cluster.local:9092 --list"
```

## Cluster Link Configuration

### Step 3: Verify Strimzi Kafka Cluster

First, ensure your Strimzi Kafka cluster is running and healthy:

```bash
# Check Strimzi cluster operator
kubectl get pods -n kafka

# Verify Kafka cluster status
kubectl get kafka -n kafka

# Check Kafka topics
kubectl get kafkatopics -n kafka

# Verify cluster is ready
kubectl wait kafka/my-cluster --for=condition=Ready --timeout=300s -n kafka
```

### Step 4: Verify Confluent Platform Cluster

Ensure your Confluent Platform cluster is running:

```bash
# Check CFK operator
kubectl get pods -n confluent

# Verify Confluent Platform components
kubectl get confluent -n confluent

# Check Kafka REST API accessibility
kubectl get svc -n confluent | grep kafka
```

### Step 5: Create Authentication Credentials

#### 5.1 Create REST API Credentials Secret

The cluster link will use basic authentication to connect to Confluent Platform:

1. Create a file named **basic.txt** with the following content:
   ```bash
   cat > basic.txt <<EOF
   username=admin
   password=Developer1
   EOF
   ```
2. Create the secret in the confluent namespace:
```bash
kubectl create secret generic rest-credential \
  --from-file=basic.txt \
  -n confluent
```

#### 5.2 Create Kafka REST Class

Define how the cluster link connects to Confluent Platform:

```yaml
# kafka-rest-class.yaml
apiVersion: platform.confluent.io/v1beta1
kind: KafkaRestClass
metadata:
  name: confluent-rest-class
  namespace: confluent
spec:
  kafkaClusterRef:
    name: kafka
    namespace: confluent
  kafkaRest:
    endpoint: http://kafka.confluent.svc.cluster.local:8090
    authentication:
      type: basic
      basic:
        secretRef: rest-credential
```

Apply the Kafka REST class:
```bash
kubectl apply -f kafka-rest-class.yaml
```

### Step 6: Create Cluster Link

#### 6.1 Cluster Link Configuration

Create the cluster link between Strimzi and Confluent Platform:

```yaml
# clusterlink.yaml
apiVersion: platform.confluent.io/v1beta1
kind: ClusterLink
metadata:
  name: strimzi-to-confluent-link
  namespace: confluent
spec:
  sourceKafkaCluster:
    clusterID: bsZhVlqpRPCgyaCs6qL1Cw  # Your Strimzi cluster ID
    bootstrapEndpoint: my-cluster-kafka-bootstrap.kafka.svc.cluster.local:9092
  destinationKafkaCluster:
    kafkaRestClassRef:
      name: confluent-rest-class
      namespace: confluent
  configs:
    security.protocol: PLAINTEXT
    replication.factor: "3"
    min.insync.replicas: "2"
  mirrorTopicOptions:
    autoCreateTopics:
      enabled: true
      topicFilters:
        - filterType: INCLUDE
          name: "sample-topic-1"
          patternType: LITERAL
        - filterType: INCLUDE
          name: "sample-topic-2"
          patternType: LITERAL
        - filterType: INCLUDE
          name: "sample-topic-3"
          patternType: LITERAL
```

#### 6.2 Important Configuration Notes

- **clusterID**: Get this from your Strimzi cluster metadata
- **bootstrapEndpoint**: Points to your Strimzi Kafka bootstrap service
- **security.protocol**: Set to PLAINTEXT for Strimzi (no SSL/TLS)
- **topicFilters**: Define which topics to replicate

#### 6.3 Apply Cluster Link

```bash
kubectl apply -f clusterlink.yaml
```

### Step 7: Verify Cluster Link Status

Check the cluster link status:

```bash
# Check cluster link status
kubectl get clusterlink -n confluent

# Get detailed information
kubectl describe clusterlink strimzi-to-confluent-link -n confluent

# Check for any events or errors
kubectl get events -n confluent --sort-by='.lastTimestamp'
```

### Step 8: Test Data Replication

#### 8.1 Add Sample Data to Strimzi Topics

Use the provided script to add sample data:

```bash
# Make script executable
chmod +x add-sample-data-kafka.sh

# Run the script
./add-sample-data-kafka.sh
```

#### 8.2 Verify Data Replication

Check if data is being replicated to Confluent Platform:

```bash
# Check mirror topics in Confluent
kubectl run kafka-consumer --image=confluentinc/cp-kafka:7.9.1 -n confluent --rm -it -- \
  bash -c "kafka-console-consumer --bootstrap-server kafka.confluent.svc.cluster.local:9092 \
  --topic sample-topic-1 --from-beginning --max-messages 5"
```

## Configuration Options

### Security Configuration

#### For Production Environments

```yaml
spec:
  configs:
    security.protocol: SASL_SSL
    sasl.mechanism: PLAIN
    sasl.jaas.config: org.apache.kafka.common.security.plain.PlainLoginModule required username="admin" password="secure-password";
    ssl.truststore.location: /path/to/truststore.jks
    ssl.truststore.password: truststore-password
```

#### For Development/Testing

```yaml
spec:
  configs:
    security.protocol: PLAINTEXT
    # No additional security config needed
```

### Topic Filtering Options

#### Include Specific Topics

```yaml
mirrorTopicOptions:
  autoCreateTopics:
    enabled: true
    topicFilters:
      - filterType: INCLUDE
        name: "important-topic"
        patternType: LITERAL
      - filterType: INCLUDE
        name: "data-.*"
        patternType: PREFIXED
```

#### Exclude Topics

```yaml
mirrorTopicOptions:
  autoCreateTopics:
    enabled: true
    topicFilters:
      - filterType: EXCLUDE
        name: "internal-.*"
        patternType: PREFIXED
      - filterType: EXCLUDE
        name: "temp-topic"
        patternType: LITERAL
```

## Monitoring and Troubleshooting

### Common Issues and Solutions

#### 1. Cluster Link Not Ready

```bash
# Check cluster link status
kubectl get clusterlink -n confluent

# Check for errors in events
kubectl get events -n confluent --sort-by='.lastTimestamp' | grep clusterlink
```

#### 2. Authentication Failures

```bash
# Verify REST credentials secret exists
kubectl get secret rest-credential -n confluent

# Check Kafka REST class configuration
kubectl describe kafkarestclass confluent-rest-class -n confluent
```

#### 3. Network Connectivity Issues

```bash
# Test connectivity from Confluent namespace to Strimzi
kubectl run test-connectivity --image=busybox -n confluent --rm -it -- \
  wget -O- http://my-cluster-kafka-bootstrap.kafka.svc.cluster.local:9092
```

### Monitoring Commands

```bash
# Watch cluster link status
kubectl get clusterlink -n confluent -w

# Check mirror topic status
kubectl get topics -n confluent

# Monitor cluster link logs
kubectl logs -n confluent -l app=cluster-link -f
```

## Cleanup

### Remove Cluster Link

```bash
# Delete the cluster link
kubectl delete clusterlink strimzi-to-confluent-link -n confluent

# Delete Kafka REST class
kubectl delete kafkarestclass confluent-rest-class -n confluent

# Delete credentials secret
kubectl delete secret rest-credential -n confluent
```

### Remove Mirror Topics

```bash
# List mirror topics
kubectl get topics -n confluent

# Delete mirror topics if needed
kubectl delete topic <mirror-topic-name> -n confluent
```

## Best Practices

### 1. Security
- Use SASL_SSL in production environments
- Implement proper authentication and authorization
- Use secrets management for credentials

### 2. Monitoring
- Set up alerts for cluster link failures
- Monitor replication lag
- Track data throughput

### 3. Performance
- Configure appropriate replication factors
- Set proper min.insync.replicas values
- Monitor resource usage

### 4. Backup and Recovery
- Document cluster link configurations
- Test failover scenarios
- Have rollback procedures ready

## References

- [Strimzi Quickstart Guide](https://strimzi.io/quickstarts/)
- [Confluent KRaft Quickstart](https://github.com/confluentinc/confluent-kubernetes-examples/blob/master/quickstart-deploy/kraft-quickstart) - Official guide for deploying Confluent Platform on Kubernetes
- [Confluent for Kubernetes Documentation](https://docs.confluent.io/operator/current/overview.html)
- [Apache Kafka MirrorMaker 2.0](https://kafka.apache.org/documentation/#georeplication)
- [Confluent Platform Cluster Linking](https://docs.confluent.io/platform/current/control-center/topics/mirror-maker-v2.html)

## Support

For issues and questions:
- Check the troubleshooting section above
- Review Confluent and Strimzi documentation
- Check Kubernetes events and logs
- Verify network connectivity between clusters
