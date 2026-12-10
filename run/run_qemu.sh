#!/bin/bash

# Function to display usage
usage() {
    echo "Usage: $0 -k <kernel_image> -r <rootfs_image> [-i <initramfs_image>]"
    echo ""
    echo "  -k <kernel_image>     Kernel Image to boot (required)"
    echo "  -r <rootfs_image>     Root filesystem / verity image on virtio (required)"
    echo "  -i <initramfs_image>  Optional initramfs (cpio.gz). When provided, the"
    echo "                        initramfs dm-verity module sets up /dev/mapper/rootfs"
    echo "                        from the backing device and the root is mounted"
    echo "                        read-only (dm-verity validation path)."
    exit 1
}

# Parse command-line options
INITRAMFS_IMAGE=""
while getopts "k:r:i:" opt; do
  case $opt in
    k) KERNEL_IMAGE="$OPTARG"
    ;;
    r) ROOTFS_IMAGE="$OPTARG"
    ;;
    i) INITRAMFS_IMAGE="$OPTARG"
    ;;
    *) usage
    ;;
  esac
done

# Check if required parameters are provided
if [ -z "$KERNEL_IMAGE" ] || [ -z "$ROOTFS_IMAGE" ]; then
    echo "Error: Both kernel and rootfs images must be specified."
    usage
fi

# Validate files exist
for f in "$KERNEL_IMAGE" "$ROOTFS_IMAGE"; do
    if [ ! -f "$f" ]; then
        echo "Error: file not found: $f"
        exit 1
    fi
done
if [ -n "$INITRAMFS_IMAGE" ] && [ ! -f "$INITRAMFS_IMAGE" ]; then
    echo "Error: initramfs not found: $INITRAMFS_IMAGE"
    exit 1
fi

# Build QEMU arguments.
QEMU_ARGS=(
    -machine virt
    -cpu cortex-a57
    -m 1024
    -nographic
    -kernel "$KERNEL_IMAGE"
    -drive file="$ROOTFS_IMAGE",format=raw,if=virtio
    -netdev user,id=net0 -device virtio-net-device,netdev=net0
)

if [ -n "$INITRAMFS_IMAGE" ]; then
    # dm-verity path: boot via initramfs. The meta-security initramfs
    # dm-verity module reads /usr/share/misc/dm-verity.env, runs veritysetup
    # (with --hash-offset=DATA_SIZE) against the backing device, creates
    # /dev/mapper/rootfs and mounts it read-only. Root must be ro here.
    QEMU_ARGS+=( -initrd "$INITRAMFS_IMAGE" )
    APPEND="root=/dev/vda ro console=ttyAMA0 rootwait"
else
    # Plain boot: mount the rootfs directly (no dm-verity validation).
    APPEND="root=/dev/vda rw console=ttyAMA0"
fi

QEMU_ARGS+=( -append "$APPEND" )

echo "Launching QEMU:"
echo "  kernel    : $KERNEL_IMAGE"
echo "  rootfs    : $ROOTFS_IMAGE"
[ -n "$INITRAMFS_IMAGE" ] && echo "  initramfs : $INITRAMFS_IMAGE (dm-verity path)"
echo "  cmdline   : $APPEND"
echo ""

qemu-system-aarch64 "${QEMU_ARGS[@]}"
