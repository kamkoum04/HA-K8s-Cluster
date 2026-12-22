# HA Kubernetes Cluster

A highly available Kubernetes cluster on DigitalOcean, created with one script. Terraform creates the servers, and Ansible installs Kubernetes on them with kubeadm.

![Architecture of the cluster: an Nginx load balancer, three masters and two workers](docs/images/architecture.png)

## What you get

- **3 masters:** if one stops, the other two keep the cluster running.
- **2 workers:** they run the applications.
- **1 Nginx load balancer:** one address for the Kubernetes API.
- **User access:** a script that creates users with their own role (RBAC).

| Part | Technology |
| --- | --- |
| Servers | DigitalOcean, Ubuntu 24.04 |
| Automation | Terraform, Ansible, Bash |
| Kubernetes | Kubernetes 1.33, kubeadm, containerd |
| Network | Calico, Ingress NGINX |
| Tools | Helm, Metrics Server |

## How it works

1. `full-deploy.sh` starts Terraform, which creates six servers.
2. The script writes the server addresses into the Ansible inventory.
3. Ansible sets up Nginx, the first master, Calico, the other masters and the workers.
4. Ansible installs Helm, Metrics Server and Ingress NGINX.

The workers and `kubectl` always use the load balancer address, so they do not depend on one master.

## Quick start

> [!WARNING]
> The script creates six paid servers and does not ask for confirmation. Follow [Remove everything](#remove-everything) when you finish.

You need [Terraform](https://developer.hashicorp.com/terraform/install), [Ansible](https://docs.ansible.com/ansible/latest/installation_guide/index.html), [kubectl](https://kubernetes.io/docs/tasks/tools/), [doctl](https://docs.digitalocean.com/reference/doctl/how-to/install/) and `jq`. You also need a [DigitalOcean API token](https://docs.digitalocean.com/reference/api/create-personal-access-token/) and an SSH key in your DigitalOcean account.

### 1. Set your values

```bash
git clone https://github.com/kamkoum04/HA-K8s-Cluster.git
cd HA-K8s-Cluster
cp terraform/terraform.auto.tfvars.example terraform/terraform.auto.tfvars
```

Open `terraform/terraform.auto.tfvars` and set your token and the ID of your SSH key. This command shows the ID:

```bash
doctl compute ssh-key list --format ID,Name
```

Git ignores this file and the Terraform state, so your token stays on your computer.

### 2. Create the cluster

```bash
./full-deploy.sh
```

You can also run the two steps one by one: `./script.sh` creates the servers, and `./deploy-k8s.sh` installs Kubernetes.

### 3. Use the cluster

```bash
ansible master1 -i ansible/inventory.ini -m fetch \
  -a "src=/home/ansible/.kube/config dest=./kubernetes/rbac/kubeconfig flat=yes"

export KUBECONFIG=$PWD/kubernetes/rbac/kubeconfig
kubectl get nodes
```

## Give access to other people

```bash
cd kubernetes/rbac
./user-manager.sh create alice namespace-administrator development
./user-manager.sh test alice namespace-administrator development
```

| Role | What the user can do |
| --- | --- |
| `cluster-administrator` | Everything |
| `namespace-administrator` | Everything in one namespace |
| `read-only-user` | See everything, also secrets, but change nothing |
| `pod-exec-user` | See pods and logs, and run commands in pods |

Read more in the [user access guide](kubernetes/README.md).

## Remove everything

```bash
terraform -chdir=terraform destroy
```

## Known limits

This is a learning project. For real production use, these points need work:

- There is only one load balancer. If it stops, the Kubernetes API is not reachable.
- The load balancer sends traffic only to the Kubernetes API, not to the applications.
- The scripts expect three masters and two workers.

## Project structure

```text
full-deploy.sh      Runs the two scripts below
script.sh           Creates the servers and writes the Ansible inventory
deploy-k8s.sh       Installs Kubernetes with Ansible
terraform/          Servers on DigitalOcean
ansible/            Playbooks, one folder for each step
kubernetes/rbac/    Roles and the user script
docs/images/        Architecture picture
```

More details: [Terraform](terraform/README.md), [Ansible](ansible/README.md), [user access](kubernetes/README.md).

## Author

Hamza Kamkoum: [GitHub](https://github.com/kamkoum04)
