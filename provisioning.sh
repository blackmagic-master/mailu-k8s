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
sudo -u ubuntu -H minikube start --driver=docker --force-systemd \
  --listen-address=0.0.0.0 --ports=80:80 --ports=443:443
export KUBECONFIG=/home/ubuntu/.kube/config
 minikube addons enable ingress
kubectl create namespace argocd
kubectl create namespace mailu
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml --server-side --force-conflicts
kubectl get pods -n argocd
sleep 120
sudo mkdir -p /opt/mailu-gitops/argo/helmcharts/mailu
sudo mkdir -p /opt/mailu-gitops/argo/applications
sudo chown -R ubuntu:ubuntu /opt/mailu-gitops
cd /opt/mailu-gitops
kubectl -n kube-system get configmap coredns -o yaml \
  | sed 's|forward \. /etc/resolv\.conf|forward . 1.1.1.1 9.9.9.9|' \
  | kubectl apply -f -
kubectl -n kube-system rollout restart deployment coredns
kubectl -n kube-system rollout status deployment coredns
HELM_BUILDKITE_APT_KEY_ID="DDF78C3E6EBB2D2CC223C95C62BA89D07698DBC6"
sudo apt-get install curl gpg --yes
curl -fsSL https://packages.buildkite.com/helm-linux/helm-debian/gpgkey > "${TMPDIR:-/tmp}/helm.asc"
if [ "$(gpg --import --import-options=show-only --with-colons "${TMPDIR:-/tmp}/helm.asc" \
        | awk -F: '$1 == "fpr" {print $10}' | head -n 1)" != "${HELM_BUILDKITE_APT_KEY_ID}" ]; then
    echo "ERROR: Unexpected Helm APT key ID: potential key compromise"
    exit 1
fi
sudo rm -f /etc/apt/sources.list.d/helm-stable-debian.list /usr/share/keyrings/helm.gpg
sudo install -m 0644 -Dt /etc/apt/keyrings/ "${TMPDIR:-/tmp}/helm.asc"
sudo tee /etc/apt/sources.list.d/helm-stable-debian.sources > /dev/null <<EOF
Types: deb
URIs: https://packages.buildkite.com/helm-linux/helm-debian/any/
Suites: any
Components: main
Signed-By: /etc/apt/keyrings/helm.asc
EOF
sudo apt-get update
sudo apt-get install helm -y
helm repo add mailu https://mailu.github.io/helm-charts/
helm repo update mailu
git clone https://github.com/blackmagic-master/mailu-k8s.git 
sudo cp mailu-k8s/values.yml /opt/mailu-gitops/argo/helmcharts/mailu/values.yml
kubectl create namespace mailu --dry-run=client -o yaml | kubectl apply -f -
TEMP_KEY=$(openssl rand -base64 24)
sudo cp mailu-k8s/mailu-secret.yml .
sed -i "s/REPLACE/$TEMP_KEY/" mailu-secret.yml
kubectl apply -f mailu-secret.yml -n mailu
sudo rm -f mailu-secret.yml
sudo cp mailu-k8s/argo/applications/mailu.yml /opt/mailu-gitops/argo/applications/mailu.yml
kubectl apply -f argo/applications/mailu.yml
openssl req -x509 -newkey rsa:2048 -nodes -days 30 \
  -keyout /tmp/tls.key -out /tmp/tls.crt \
  -subj "/CN=mail.example.co" \
  -addext "subjectAltName=DNS:mail.example.co"
kubectl create secret tls mailu-certificates -n mailu \
  --cert=/tmp/tls.crt --key=/tmp/tls.key