# ubton-build

Reproducible build system for **Ubton OS**, a lean Ubuntu 24.04 LTS derivative.

This repository turns the official Ubuntu archive into a bootable live ISO:

- `debootstrap` from `noble` (Ubuntu 24.04 LTS)
- a curated, no-snap package set
- Ubton packages built from [`ubton-packages`](https://github.com/ubton-os/ubton-packages)
- overlays from [`ubton-desktop`](https://github.com/ubton-os/ubton-desktop), [`ubton-firefox`](https://github.com/ubton-os/ubton-firefox) and [`ubton-installer`](https://github.com/ubton-os/ubton-installer)
- a zstd-compressed squashfs
- a hybrid BIOS/UEFI ISO built with GRUB

The build runs inside a pinned Ubuntu 24.04 container, so the host only needs Docker, ~15 GB of free disk and a network connection.

## Quick start

```bash
git clone https://github.com/ubton-os/ubton.git
cd ubton
make bootstrap
make build
```

Or build this repository standalone. It will fetch the component repositories at the refs pinned in `components.yaml`:

```bash
git clone https://github.com/ubton-os/ubton-build.git
cd ubton-build
./build.sh
```

Output:

```
out/ubton-1.0.0-amd64.iso
out/ubton-1.0.0-amd64.iso.sha256
out/ubton-1.0.0-amd64.manifest
```

## Commands

| Command | Purpose |
| --- | --- |
| `./build.sh` | Build packages, rootfs, ISO and verify it |
| `./build.sh packages` | Build the Ubton `.deb` packages only |
| `./build.sh rootfs` | Build the root filesystem only |
| `./build.sh iso` | Assemble the ISO from an existing rootfs |
| `./build.sh shell` | Open a shell inside the built rootfs |
| `./build.sh test` | Boot the ISO in QEMU (BIOS, 1 GB RAM) |
| `./build.sh verify` | Verify checksums and ISO structure |
| `./build.sh clean` | Remove `.work/` and `out/` |

## Build configuration

Defaults live in [`config/build.conf`](config/build.conf). Everything can be overridden with environment variables, for example:

```bash
UBUNTU_SUITE=noble UBUNTU_MIRROR=http://azure.archive.ubuntu.com/ubuntu ./build.sh
UBTON_SQUASHFS_LEVEL=19 ./build.sh
UBTON_NO_DOCKER=1 sudo -E ./build.sh   # host build, Debian/Ubuntu only
```

The build is designed to be deterministic in layout, not byte-for-byte reproducible. Package versions come from the Ubuntu archive at build time; the ISO manifest records exactly what went in.

## Requirements

- Linux host with Docker 24+
- 4 GB RAM minimum, 8 GB recommended
- 15 GB free disk
- Network access to `archive.ubuntu.com`, `packages.mozilla.org` and the component repositories

## Layout

```
build.sh                 entry point (host + container)
config/
  build.conf             version, suite, mirror, ISO settings
  packages/              package lists, one concern per file
  hooks/                 chroot hooks, run in order
  apt/                   apt sources and pins
docker/                  pinned build container
iso/                     GRUB configuration and ISO metadata
scripts/                 build, fetch, test and verification helpers
```

## Design rules

1. **No snapd.** Firefox comes from Mozilla's APT repository.
2. **No recommends by default.** The package set is explicit.
3. **Components are separate repositories.** The build composes them; it does not vendor them.
4. **Everything is pinned.** `components.yaml` records the exact component refs.
5. **The ISO is tested.** `./build.sh test` boots it in QEMU with 1 GB RAM.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
