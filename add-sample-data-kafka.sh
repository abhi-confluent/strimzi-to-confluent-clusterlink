#!/bin/bash

# Script to add sample data to Strimzi Kafka topics
# This script will be run once the Kafka cluster is ready

echo "Adding sample data to Strimzi Kafka topics..."

# Wait for topics to be ready
echo "Waiting for topics to be ready..."
kubectl wait --for=condition=ready kafkatopic/sample-topic-1 -n kafka --timeout=60s
kubectl wait --for=condition=ready kafkatopic/sample-topic-2 -n kafka --timeout=60s
kubectl wait --for=condition=ready kafkatopic/sample-topic-3 -n kafka --timeout=60s

# Get the Kafka bootstrap service
KAFKA_BOOTSTRAP="my-cluster-kafka-bootstrap.kafka.svc.cluster.local:9092"

# Create a temporary pod to run kafka-console-producer
echo "Creating temporary pod to add sample data..."

cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: kafka-producer-pod
  namespace: kafka
spec:
  containers:
  - name: kafka-producer
    image: confluentinc/cp-kafka:7.9.1
    command:
    - /bin/bash
    - -c
    - |
      echo "Adding sample data to sample-topic-1..."
      echo "Record 1: Hello from Strimzi Kafka" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-1
      echo "Record 2: This is sample data for migration" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-1
      echo "Record 3: Testing cluster link functionality" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-1
      echo "Record 4: Fourth message for testing" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-1
      echo "Record 5: Fifth message for testing" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-1
      
      echo "Adding sample data to sample-topic-2..."
      echo "Record 1: Sample message for topic 2" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-2
      echo "Record 2: Another test message" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-2
      echo "Record 3: Third message for testing" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-2
      echo "Record 4: Fourth message for topic 2" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-2
      echo "Record 5: Fifth message for topic 2" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-2
      
      echo "Adding sample data to sample-topic-3..."
      echo "Record 1: Final topic sample data" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-3
      echo "Record 2: More test messages" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-3
      echo "Record 3: Last sample message" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-3
      echo "Record 4: Fourth message for topic 3" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-3
      echo "Record 5: Fifth message for topic 3" | kafka-console-producer --bootstrap-server $KAFKA_BOOTSTRAP --topic sample-topic-3
      
      echo "Sample data added successfully!"
    env:
    - name: KAFKA_BOOTSTRAP
      value: "$KAFKA_BOOTSTRAP"
  restartPolicy: Never
EOF

echo "Waiting for producer pod to complete..."
kubectl wait --for=condition=ready pod/kafka-producer-pod -n kafka --timeout=60s

# Wait for the pod to complete
kubectl wait --for=jsonpath='{.status.phase}'=Succeeded pod/kafka-producer-pod -n kafka --timeout=300s

# Show the logs
echo "Producer pod logs:"
kubectl logs kafka-producer-pod -n kafka

# Clean up
echo "Cleaning up producer pod..."
kubectl delete pod kafka-producer-pod -n kafka

echo "Sample data has been added to all topics!"
