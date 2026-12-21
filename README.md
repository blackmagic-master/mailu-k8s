# Mailu Kubernetes deployment on AWS

This repository provisions an Ubuntu EC2 instance on AWS and installs a single-node Kubernetes environment running [Mailu](https://mailu.io/) through Argo CD.

## Architecture

- AWS VPC, public subnet, internet gateway, route table, security group, EC2 instance, and SSH key pair managed by Terraform
- Docker-based Minikube cluster on Ubuntu
- Argo CD for GitOps deployment
- Mailu Helm chart deployed in the `mailu` namespace
- Persistent Mailu storage backed by a 5 GiB Kubernetes PVC
- Nginx ingress with host-based HTTP/HTTPS routing

The default domain and host are placeholders:

```yaml
domain: example.com
hostnames:
  - mail.example.com
```

Before deployment, replace every `example.com` placeholder with your own domain, for example `example.net` and `mail.example.net`. Replace both the base domain and Mail hostname consistently throughout the repository.

Search all placeholders before deployment:

```bash
rg -n "example\.com" .
```

Relevant locations include `values.yml`, `argo/helmcharts/mailu/values.yml`, `provisioning.sh`, `mailu-secret.yml`, and `argo/applications/mailu.yml`. Use a case-sensitive, repository-wide replacement appropriate for your operating system, and review the resulting diff before applying it.

## Repository layout

| Path | Purpose |
| --- | --- |
| `main.tf` | AWS networking and EC2 resources |
| `variables.tf` | Terraform input variables |
| `outputs.tf` | Instance, network, and key outputs |
| `terraform.tfvars` | Example Terraform configuration |
| `provisioning.sh` | EC2 bootstrap script |
| `values.yml` | Mailu Helm values |
| `argo/applications/mailu.yml` | Argo CD application |
| `argo/helmcharts/mailu/values.yml` | Values source referenced from Git |
| `mailu-secret.yml` | Mailu secret template |

## Prerequisites

- Terraform 1.5 or newer
- AWS credentials with permission to manage EC2, VPC, and related resources
- An AWS region containing the requested AMI and availability zone
- A public IP or CIDR range for restricted SSH/API access
- A domain whose DNS can point to the EC2 public IP

Install the AWS Terraform provider automatically with `terraform init`; no local Kubernetes tools are required before deployment.

## Configuration

1. Restrict access in `terraform.tfvars`:

   ```hcl
   ssh_allowed_cidrs     = ["203.0.113.10/32"]
   kubectl_allowed_cidrs = ["203.0.113.10/32"]
   ```

   Replace the example address with the public IP from which you will administer the server.

2. Choose a suitable EC2 instance size and AWS region.

3. Replace the example Mailu domain in both values files:

   - `values.yml`
   - `argo/helmcharts/mailu/values.yml`

4. Replace `your_password_here` in `mailu-secret.yml` with a strong initial admin password. The bootstrap script also generates a random `secret-key` automatically.

5. If this repository is maintained on a different GitHub remote or branch, update the repository URLs and `targetRevision` in:

   - `provisioning.sh`
   - `argo/applications/mailu.yml`

Keep the two Mailu values files synchronized because the provisioning script installs `values.yml` locally and Argo CD reads `argo/helmcharts/mailu/values.yml` from Git.

## Deploy

Initialize and review the Terraform plan:

```bash
terraform init
terraform plan
```

Create the infrastructure:

```bash
terraform apply
```

Afterward, retrieve the public IP and SSH key information:

```bash
terraform output mailu_public_ip
terraform output key_pair_name
```

Terraform writes the generated private key to `minikubekp.pem` with mode `0400`.

```bash
ssh -i minikubekp.pem ubuntu@"$(terraform output -raw mailu_public_ip)"
```

Provisioning may take several minutes. It installs Docker, kubectl, Minikube, Argo CD, Helm, and the Mailu application.

## Post-deployment

On the EC2 instance, verify the cluster and application:

```bash
kubectl get nodes
kubectl get pods -n argocd
kubectl get pods -n mailu
kubectl get applications -n argocd
```

Argo CD will reconcile the `mailu` application using `argo/applications/mailu.yml`. Get the Argo CD server password when local access is needed:

```bash
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 --decode
```

Mailu is exposed on ports 80 and 443. Create DNS records before relying on automatic certificate provisioning. The generated sample TLS certificate is intended only as a bootstrap credential and is valid for 30 days for `mail.example.co`.

The Helm values contain a cert-manager ingress annotation, but cert-manager is not installed by this repository's bootstrap script. Install and configure cert-manager, or otherwise provide valid ingress certificates, before production use.

The AWS security group currently exposes web ports to all IPv4 addresses. Add inbound rules for all required Mailu mail ports before enabling external mail delivery.

## Destroy

Remove the AWS and Terraform-managed resources:

```bash
terraform destroy
```

The bootstrap-generated Kubernetes state is not separately preserved outside the EC2 instance. Back up the Mailu PVC and any external DNS or certificate state before destruction.

## Security notes

- Do not commit real Mailu passwords or Kubernetes secrets.
- Keep `terraform.tfstate*` and `*.pem` out of version control; both patterns are listed in `.gitignore`.
- Use a private or remotely managed Terraform state for sensitive infrastructure values.
- Restrict SSH and Kubernetes API access to trusted CIDRs.
- Replace placeholder domains and certificates before production use.

## Domain configuration

Replace `example.com` and `mail.example.com` in this repository with your registered base domain and mail hostname. For example, if your domain is `example.net`, use `example.net` as the base domain and `mail.example.net` as the mail hostname.

The EC2 public IP can be retrieved with:

```bash
terraform output -raw mailu_public_ip
```

### Example DNS setup

| Type | Name | Value | Purpose |
| --- | --- | --- | --- |
| A | `mail.example.com` | Public IP address of the EC2/front node | Address of the mail server |
| MX | `example.com` | `10 mail.example.com` | Server that accepts mail for the domain |
| TXT (SPF) | `example.com` | `v=spf1 mx a:mail.example.com -all` | Servers allowed to send mail for the domain |
| TXT (DKIM) | `dkim._domainkey.example.com` | Value from the Mailu administration panel | Public key used to verify signed messages |
| TXT (DMARC) | `_dmarc.example.com` | `v=DMARC1; p=quarantine; rua=mailto:admin@example.com` | Policy for messages that fail SPF or DKIM |
| PTR | Public IP address of the EC2/front node | `mail.example.com` | Reverse DNS lookup used to verify the sender |

Create the PTR/reverse DNS record with the provider that owns the EC2 public IP. An ordinary DNS provider usually cannot create PTR records for AWS addresses. Configure DNS delegation or AWS support may be required.

After DNS propagation, verify the public records:

```bash
dig +short mail.example.com A
dig +short example.com MX
dig +short example.com TXT
dig +short dkim._domainkey.example.com TXT
dig +short _dmarc.example.com TXT
```

Create the DKIM record after Mailu is running, and copy the exact public-key value generated in the Mailu administration panel. Do not publish the DKIM private key.

## Author

Created by BlackMagic-Master - Szymon G.
