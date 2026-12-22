#!/bin/bash

# Simple script to provision infrastructure and update Ansible configs

# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Paths
TERRAFORM_DIR="$SCRIPT_DIR/terraform"
ANSIBLE_DIR="$SCRIPT_DIR/ansible"

echo "📦 Starting Terraform deployment..."

# Check if terraform.auto.tfvars exists
if [ ! -f "$TERRAFORM_DIR/terraform.auto.tfvars" ]; then
    echo "❌ Error: terraform.auto.tfvars not found!"
    echo ""
    echo "📝 Create it from the example:"
    echo "   cp $TERRAFORM_DIR/terraform.auto.tfvars.example $TERRAFORM_DIR/terraform.auto.tfvars"
    echo "   # Edit with your DigitalOcean token and SSH key ID"
    exit 1
fi

# Run terraform
cd "$TERRAFORM_DIR"
echo "🔄 Initializing Terraform..."
terraform init -reconfigure || exit 1

echo "⏳ Applying Terraform configuration (this may take a few minutes)..."
terraform apply -auto-approve || exit 1

echo "📋 Updating Ansible configuration files..."

# Extract IPs from terraform
lb_ip=$(terraform output -raw lb_ip 2>/dev/null)
if [ -z "$lb_ip" ]; then
    echo "❌ Error: Could not extract load balancer IP from Terraform output"
    exit 1
fi

master_ips=($(terraform output -json 2>/dev/null | jq -r '.master_ips.value[]' 2>/dev/null))
worker_ips=($(terraform output -json 2>/dev/null | jq -r '.worker_ips.value[]' 2>/dev/null))

echo "Load Balancer: $lb_ip"
echo "Masters: ${master_ips[*]}"
echo "Workers: ${worker_ips[*]}"

# Generate inventory.ini
cat > "$ANSIBLE_DIR/inventory.ini" << EOF
[lb]
lb1 ansible_host=$lb_ip

[masters]
master1 ansible_host=${master_ips[0]}
master2 ansible_host=${master_ips[1]}
master3 ansible_host=${master_ips[2]}

[workers]
worker1 ansible_host=${worker_ips[0]}
worker2 ansible_host=${worker_ips[1]}

[all:vars]
ansible_user=ansible
EOF

# Update vars.yml - simple replacement
sed -i "s/lb_ip: \".*\"/lb_ip: \"$lb_ip\"/" "$ANSIBLE_DIR/vars.yml"

# Replace master_ips section cleanly
sed -i '/^master_ips:/,/^[a-zA-Z_]/{ /^[a-zA-Z_]/!d; }' "$ANSIBLE_DIR/vars.yml"
sed -i "/^master_ips:/ a\\
  - \"${master_ips[0]}\"\\
  - \"${master_ips[1]}\"\\
  - \"${master_ips[2]}\"" "$ANSIBLE_DIR/vars.yml"

echo "✅ Terraform deployment completed"
echo "✅ inventory.ini updated"
echo "✅ vars.yml updated"

# Prepare all nodes via SSH
all_ips=("$lb_ip" "${master_ips[@]}" "${worker_ips[@]}")

for ip in "${all_ips[@]}"; do
  # Skip empty IPs
  if [ -z "$ip" ] || [ "$ip" == "null" ]; then
    continue
  fi
  
  echo "🔧 Configuring ansible user on $ip..."

  ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 root@"$ip" "bash -s" <<'SSHEOF'
    id ansible &>/dev/null || adduser --disabled-password --gecos "" ansible
    usermod -aG sudo ansible
    echo "ansible  ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/ansible
    mkdir -p /home/ansible/.ssh
    cp /root/.ssh/authorized_keys /home/ansible/.ssh/authorized_keys
    chown -R ansible:ansible /home/ansible/.ssh
    chmod 700 /home/ansible/.ssh
    chmod 600 /home/ansible/.ssh/authorized_keys
SSHEOF

  if [ $? -eq 0 ]; then
    echo "✅ Done on $ip."
  else
    echo "⚠️  Warning: Failed to configure $ip. It might not be ready yet."
  fi
done

echo "🎉 All ready! Now run: $SCRIPT_DIR/deploy-k8s.sh"
