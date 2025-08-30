# Makefile for Air-Gapped K3s Multi-Cluster Deployment
.PHONY: help prepare download verify

help:
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} /^[a-zA-Z_-]+:.*?##/ { printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

download:
	bash scripts/download-artifacts.sh

##@ Air-Gap Setup
verify:
	@echo "Verifying offline artifacts..."
	@test -f ./offline-artifacts/binaries/k3s-v1.28.8+k3s1 || (echo "K3s binary missing" && exit 1)
	@test -f ./offline-artifacts/binaries/cilium || (echo "Cilium CLI missing" && exit 1)
	@test -f ./offline-artifacts/binaries/argocd-linux-amd64 || (echo "ArgoCD CLI missing" && exit 1)
	@test -f ./offline-artifacts/images/ubuntu-22.04-cloudimg-amd64.img || (echo "Ubuntu image missing" && exit 1)
	@test -f ./offline-artifacts/images/k3s-airgap-images-amd64.tar.gz || (echo "K3s images missing" && exit 1)
	@test -f ./offline-artifacts/images/cilium-images.tar.gz || (echo "Cilium images missing" && exit 1)
	@test -f ./offline-artifacts/images/argocd-images.tar.gz || (echo "ArgoCD images missing" && exit 1)
	@test -f ./offline-artifacts/manifests/argocd-install.yaml || (echo "ArgoCD manifests missing" && exit 1)
	@test -f ./offline-artifacts/packages/ubuntu-packages.tar.gz || (echo "Ubuntu packages missing" && exit 1)
	@test -f ./offline-artifacts/packages/python-packages.tar.gz || (echo "Python packages missing" && exit 1)
	@echo "All offline artifacts verified"

install-offline:
	bash scripts/load-offline-packages.sh

setup-infrastructure:
	bash scripts/setup-offline-registry.sh

##@ Deployment
airgap-provision:
	python -m ansible playbook playbooks/airgap-provision.yaml

airgap-deploy:
	python -m ansible playbook -i inventories/dynamic/hosts.yaml playbooks/airgap-site.yaml

##@ Full Workflow
airgap-full:
	make verify
	make airgap-provision
	sleep 90
	make airgap-deploy

ping:
	ansible all -i inventories/dynamic/hosts.yaml -m ping

##@ Cleanup
destroy:
	python -m ansible playbook playbooks/destroy-proxmox.yaml

clean-artifacts:
	rm -rf ./offline-artifacts/*

##@ Configuration
edit-proxmox:
	${EDITOR:-nano} proxmox_vars.yaml

edit-airgap:
	${EDITOR:-nano} group_vars/all_airgap.yaml

edit-global:
	${EDITOR:-nano} group_vars/all.yaml