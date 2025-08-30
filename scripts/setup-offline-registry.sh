#!/bin/bash
# Sets up local container registry and HTTP server for air-gap environment

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
ARTIFACTS_DIR="${PROJECT_DIR}/offline-artifacts"

REGISTRY_PORT="5000"
REGISTRY_DATA="/opt/registry"
HTTP_PORT="8080"
HTTP_ROOT="/opt/artifacts"

echo "🔧 Setting up offline infrastructure services..."

# Check if artifacts exist
if [ ! -d "$ARTIFACTS_DIR" ]; then
    echo "Artifacts directory not found: $ARTIFACTS_DIR"
    echo "Please run scripts/download-artifacts.sh first"
    exit 1
fi

# Install Docker if not present
if ! command -v docker &> /dev/null; then
    echo "Installing Docker from offline packages..."
    cd "$ARTIFACTS_DIR/packages"
    tar -xzf ubuntu-packages.tar.gz
    sudo dpkg -i ubuntu-packages/docker*.deb || sudo apt-get install -f -y
fi

# Create directories
sudo mkdir -p ${REGISTRY_DATA} ${HTTP_ROOT}

# Load registry image
echo "Loading registry image..."
gunzip -c "$ARTIFACTS_DIR/images/registry.tar.gz" | docker load

# Setup container registry
echo "Setting up container registry on port ${REGISTRY_PORT}..."
docker run -d \
  --name registry \
  --restart=always \
  -p ${REGISTRY_PORT}:5000 \
  -v ${REGISTRY_DATA}:/var/lib/registry \
  -v "$ARTIFACTS_DIR/registry/registry-config.yml":/etc/docker/registry/config.yml \
  registry:2

# Setup HTTP server for artifacts
echo "Setting up HTTP server on port ${HTTP_PORT}..."
sudo cp -r "$ARTIFACTS_DIR"/* ${HTTP_ROOT}/

# Install and configure nginx
echo "Installing nginx from offline packages..."
cd "$ARTIFACTS_DIR/packages"
tar -xzf ubuntu-packages.tar.gz
sudo dpkg -i ubuntu-packages/nginx*.deb || sudo apt-get install -f -y

# Configure nginx
sudo tee /etc/nginx/sites-available/artifacts > /dev/null << EOF
server {
    listen ${HTTP_PORT};
    server_name _;
    
    location / {
        root ${HTTP_ROOT};
        autoindex on;
        autoindex_exact_size off;
        autoindex_localtime on;
    }
    
    location /health {
        access_log off;
        return 200 "healthy\n";
        add_header Content-Type text/plain;
    }
}
EOF

sudo ln -sf /etc/nginx/sites-available/artifacts /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default
sudo systemctl restart nginx

# Load and push container images to local registry
echo "Loading container images into local registry..."

# Load Cilium images
echo "Loading Cilium images..."
gunzip -c "$ARTIFACTS_DIR/images/cilium-images.tar.gz" | docker load

# Load ArgoCD images
echo "Loading ArgoCD images..."
gunzip -c "$ARTIFACTS_DIR/images/argocd-images.tar.gz" | docker load

# Tag and push images to local registry
images=(
  "rancher/mirrored-pause:3.6"
  "cilium/cilium:v1.15.1"
  "cilium/operator-generic:v1.15.1"
  "quay.io/argoproj/argocd:v2.10.2"
  "redis:7.0.11-alpine"
)

for image in "${images[@]}"; do
  # Extract image name without registry
  image_name=$(echo ${image} | sed 's|.*/||')
  
  # Tag for local registry
  docker tag ${image} localhost:${REGISTRY_PORT}/${image_name}
  
  # Push to local registry
  docker push localhost:${REGISTRY_PORT}/${image_name}
  
  echo "Pushed ${image_name} to local registry"
done

echo "Offline infrastructure setup complete!"
echo ""
echo "Container Registry: http://localhost:${REGISTRY_PORT}/v2/_catalog"
echo "HTTP Artifact Server: http://localhost:${HTTP_PORT}"
echo ""
echo "Services Status:"
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"