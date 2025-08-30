set -e

USB_PATH="${1:-./offline-artifacts}"
echo "Preparing air-gap artifacts in: ${USB_PATH}"
mkdir -p ${USB_PATH}/{binaries,images,manifests,packages,registry}

# Download binaries
echo "Downloading binaries..."
wget -O ${USB_PATH}/binaries/k3s-v1.28.8+k3s1 \
  https://github.com/k3s-io/k3s/releases/download/v1.28.8+k3s1/k3s
chmod +x ${USB_PATH}/binaries/k3s-v1.28.8+k3s1

wget -O ${USB_PATH}/binaries/cilium-linux-amd64.tar.gz \
  https://github.com/cilium/cilium-cli/releases/latest/download/cilium-linux-amd64.tar.gz
tar -xzf ${USB_PATH}/binaries/cilium-linux-amd64.tar.gz -C ${USB_PATH}/binaries/

wget -O ${USB_PATH}/binaries/argocd-linux-amd64 \
  https://github.com/argoproj/argo-cd/releases/download/v2.10.2/argocd-linux-amd64
chmod +x ${USB_PATH}/binaries/argocd-linux-amd64

# Download images
echo "Downloading container images..."
wget -O ${USB_PATH}/images/ubuntu-22.04-cloudimg-amd64.img \
  https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.img

wget -O ${USB_PATH}/images/k3s-airgap-images-amd64.tar.gz \
  https://github.com/k3s-io/k3s/releases/download/v1.28.8+k3s1/k3s-airgap-images-amd64.tar.gz

# Download manifests
echo "Downloading manifests..."
wget -O ${USB_PATH}/manifests/argocd-install.yaml \
  https://raw.githubusercontent.com/argoproj/argo-cd/v2.10.2/manifests/install.yaml

# Download and package Cilium chart
helm repo add cilium https://helm.cilium.io/
helm pull cilium/cilium --version 1.15.1 -d ${USB_PATH}/manifests/
echo "Pulling container images..."
images=(
  "rancher/mirrored-pause:3.6"
  "cilium/cilium:v1.15.1"
  "cilium/operator-generic:v1.15.1"
  "quay.io/argoproj/argocd:v2.10.2"
  "redis:7.0.11-alpine"
)

for image in "${images[@]}"; do
  echo "Pulling ${image}..."
  docker pull ${image}
done

# Save images for air-gap
echo "Saving images for air-gap..."
docker save "${images[@]}" | gzip > ${USB_PATH}/images/cilium-images.tar.gz
docker save quay.io/argoproj/argocd:v2.10.2 redis:7.0.11-alpine | gzip > ${USB_PATH}/images/argocd-images.tar.gz

# Download Ubuntu packages
echo "Downloading Ubuntu packages..."
mkdir -p /tmp/ubuntu-packages
apt-get update
apt-get download --download-only \
  curl wget unzip htop vim open-iscsi nfs-common socat conntrack \
  ca-certificates gnupg lsb-release apt-transport-https \
  software-properties-common python3 python3-pip
mv /var/cache/apt/archives/*.deb /tmp/ubuntu-packages/
tar -czf ${USB_PATH}/packages/ubuntu-packages.tar.gz -C /tmp ubuntu-packages

# Download Python packages
echo "Downloading Python packages..."
pip3 download ansible proxmoxer requests -d /tmp/python-packages/
tar -czf ${USB_PATH}/packages/python-packages.tar.gz -C /tmp python-packages

echo "USB artifact preparation complete!"
echo "Artifacts location: ${USB_PATH}"
echo "Total size: $(du -sh ${USB_PATH} | cut -f1)"