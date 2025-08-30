#!/bin/bash
# Loads offline packages on target nodes

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
ARTIFACTS_DIR="${PROJECT_DIR}/offline-artifacts"

echo "Loading offline packages..."
if [[ $EUID -ne 0 ]]; then
   echo "This script must be run as root (use sudo)"
   exit 1
fi

if [ -f "$ARTIFACTS_DIR/packages/python-packages.tar.gz" ]; then
    echo "Installing Python packages..."
    cd /tmp
    tar -xzf "$ARTIFACTS_DIR/packages/python-packages.tar.gz"
    pip3 install --no-index --find-links ./python-packages ansible proxmoxer requests
    rm -rf ./python-packages
    echo "Python packages installed"
fi

if [ -f "$ARTIFACTS_DIR/packages/ubuntu-packages.tar.gz" ]; then
    echo "Installing Ubuntu packages..."
    cd /tmp
    tar -xzf "$ARTIFACTS_DIR/packages/ubuntu-packages.tar.gz"
    
    # Create local repository
    mkdir -p /opt/local-repo
    cp ubuntu-packages/*.deb /opt/local-repo/
    cd /opt/local-repo
    dpkg-scanpackages . /dev/null | gzip -9c > Packages.gz
        echo "deb [trusted=yes] file:///opt/local-repo ./" > /etc/apt/sources.list.d/local.list
    
    if [ -f /etc/apt/sources.list ]; then
        mv /etc/apt/sources.list /etc/apt/sources.list.bak
    fi
    echo "# External repositories disabled for air-gap mode" > /etc/apt/sources.list
    
    apt-get update
    apt-get install -y --allow-unauthenticated \
        curl wget unzip htop vim open-iscsi nfs-common socat conntrack
    rm -rf /tmp/ubuntu-packages
    echo "Ubuntu packages installed"
fi

echo "Offline package loading complete!"