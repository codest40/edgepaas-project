#!/bin/bash
set -euo pipefail

#DEVICE="/dev/nvme1n1"
DEVICE="/dev/sdf"
MOUNT="/var/lib/docker"
LABEL="docker-data"
SENTINEL="$MOUNT/.docker-ebs-initialized"

# --------------------------------------------------
# Check whether Docker EBS was previously initialized
# --------------------------------------------------
if [[ -f "$SENTINEL" ]]; then

    # Verify that the mountpoint is still mounted
    if ! mountpoint -q "$MOUNT"; then
        echo "ERROR: Sentinel exists, but $MOUNT is not mounted."
        echo "Refusing to modify the existing deployment."
        exit 1
    fi

    ACTUAL_LABEL=$(findmnt -n -o LABEL --mountpoint "$MOUNT")
    ACTUAL_FS=$(findmnt -n -o FSTYPE --mountpoint "$MOUNT")

    if [[ "$ACTUAL_LABEL" != "$LABEL" ]]; then
        echo "ERROR: Unexpected filesystem label: $ACTUAL_LABEL"
        echo "Expected: $LABEL"
        exit 1
    fi

    if [[ "$ACTUAL_FS" != "xfs" ]]; then
        echo "ERROR: Unexpected filesystem type: $ACTUAL_FS"
        echo "Expected: xfs"
        exit 1
    fi

    echo "Docker EBS already initialized and correctly mounted."
    exit 0
fi

# --------------------------------------------------
# Stop Docker safely before mounting the new volume
# --------------------------------------------------
systemctl stop docker || true

# --------------------------------------------------
# Format device if it has no filesystem
# --------------------------------------------------
if ! blkid "$DEVICE" >/dev/null 2>&1; then
    mkfs.xfs "$DEVICE"
fi

# --------------------------------------------------
# Ensure mount directory exists
# --------------------------------------------------
mkdir -p "$MOUNT"

# --------------------------------------------------
# Assign filesystem label
# --------------------------------------------------
xfs_admin -L "$LABEL" "$DEVICE" || true

# --------------------------------------------------
# Add filesystem to fstab if not already present
# --------------------------------------------------
if ! grep -q "LABEL=$LABEL" /etc/fstab; then
    echo "LABEL=$LABEL $MOUNT xfs defaults,nofail 0 2" >> /etc/fstab
fi

# --------------------------------------------------
# Mount the volume
# --------------------------------------------------
mount -a

# Verify mount
mountpoint -q "$MOUNT" || {
    echo "ERROR: Docker volume mount failed."
    exit 1
}

ACTUAL_LABEL=$(findmnt -n -o LABEL --mountpoint "$MOUNT")
ACTUAL_FS=$(findmnt -n -o FSTYPE --mountpoint "$MOUNT")

if [[ "$ACTUAL_LABEL" != "$LABEL" || "$ACTUAL_FS" != "xfs" ]]; then
    echo "ERROR: Mounted filesystem verification failed."
    echo "Label: $ACTUAL_LABEL"
    echo "Filesystem: $ACTUAL_FS"
    exit 1
fi

# --------------------------------------------------
# Start Docker
# --------------------------------------------------
systemctl enable docker
systemctl start docker

# --------------------------------------------------
# Wait for Docker daemon to become ready
# --------------------------------------------------
echo "Waiting for Docker daemon to be ready..."

docker_ready=false

for i in {1..20}; do
    if docker info >/dev/null 2>&1; then
        docker_ready=true
        echo "Docker daemon is ready!"
        break
    fi

    echo "Docker not ready yet... retrying ($i/20)"
    sleep 3
done

if [[ "$docker_ready" != true ]]; then
    echo "ERROR: Docker failed to become ready."
    exit 1
fi

# --------------------------------------------------
# Mark initialization complete
# --------------------------------------------------
touch "$SENTINEL"

echo "Docker disk setup completed successfully."
