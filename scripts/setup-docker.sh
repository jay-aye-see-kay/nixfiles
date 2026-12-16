#!/usr/bin/env bash
# Run on the Mac after Home Manager activation. Requires Lima, Docker and yq v4.
# Enabling Rosetta or refreshing certificates interrupts running containers.
set -euo pipefail

vm=${LIMA_HOME:-$HOME/.lima}/docker
export DOCKER_HOST="unix://$vm/sock/docker.sock"
unset DOCKER_CONTEXT

if [[ ! -f $vm/lima.yaml ]]; then
    limactl start -y --name=docker --vm-type=vz --cpus=6 --memory=8 --disk=100 \
        --mount-none --rosetta template:docker
else
    # Don't expose an existing VM's host directories to sandboxed Docker clients.
    mounts=$(yq '.mounts | length' "$vm/lima.yaml")
    if [[ $mounts != 0 ]]; then
        echo 'Existing docker VM has host mounts; review its configuration before continuing.' >&2
        exit 1
    fi
    rosetta=$(yq '.vmOpts.vz.rosetta.enabled and .vmOpts.vz.rosetta.binfmt' "$vm/lima.yaml")
    if [[ $rosetta != true ]]; then
        if [[ $(limactl list docker --format '{{.Status}}') == Running ]]; then
            limactl stop docker
        fi
        limactl edit docker --rosetta --start=false
    fi
    limactl start -y docker
fi

# The daemon pulls images using Ubuntu's trust store, not the macOS Keychain.
netskope='/Library/Application Support/Netskope/STAgent/data'
if [[ -d $netskope ]]; then
    guest=(limactl shell --workdir / docker)
    staging=$("${guest[@]}" mktemp -d)
    trap '"${guest[@]}" rm -rf -- "$staging"' EXIT
    limactl copy "$netskope/nscacert.pem" "docker:$staging/netskope-root.crt"
    limactl copy "$netskope/nstenantcert.pem" "docker:$staging/netskope-tenant.crt"
    "${guest[@]}" bash -s -- "$staging" <<'GUEST'
set -euo pipefail
cd "$1"
trust=/usr/local/share/ca-certificates
for cert in netskope-*.crt; do
    openssl x509 -in "$cert" -noout -checkend 0
done
if ! cmp -s netskope-root.crt "$trust/netskope-root.crt" ||
   ! cmp -s netskope-tenant.crt "$trust/netskope-tenant.crt"; then
    sudo install -m 0644 netskope-*.crt "$trust/"
    sudo update-ca-certificates
    systemctl --user restart docker
fi
GUEST
fi

# Test execution, not just whether the registry offers both platforms.
for platform in arm64 amd64; do
    docker run --rm --platform "linux/$platform" busybox uname -m
done
