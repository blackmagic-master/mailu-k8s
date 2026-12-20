#!/bin/bash
set -euo pipefail
sudo apt-get update
sudo apt-get install -y ca-certificates curl
curl -fsSL https://get.docker.com -o /tmp/get-docker.sh
sudo sh /tmp/get-docker.sh
sudo usermod -aG docker ubuntu
curl -fsSLo /tmp/kubectl \
  "https://dl.k8s.io/release/v1.30.1/bin/linux/amd64/kubectl"
sudo install -m 0755 /tmp/kubectl /usr/local/bin/kubectl
kubectl version --client
curl -fsSLo /tmp/minikube \
  "https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64"
sudo install -m 0755 /tmp/minikube /usr/local/bin/minikube
rm -f /tmp/get-docker.sh /tmp/kubectl /tmp/minikube
sudo -u ubuntu -H minikube start --driver=docker --force-systemd