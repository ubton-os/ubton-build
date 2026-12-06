# syntax=docker/dockerfile:1
ARG UBUNTU_BASE=ubuntu:24.04
FROM ${UBUNTU_BASE}

ENV DEBIAN_FRONTEND=noninteractive
ENV LC_ALL=C
ENV LANG=C

# Build hosts without working IPv6 otherwise hang on archive.ubuntu.com.
# Force IPv4 for apt and for the wget that debootstrap calls.
RUN printf 'Acquire::ForceIPv4 "true";\nAcquire::Retries "4";\nAcquire::http::Timeout "30";\nAcquire::https::Timeout "30";\n' \
      > /etc/apt/apt.conf.d/99force-ipv4 \
 && printf 'prefer-family = IPv4\ntimeout = 30\ntries = 5\n' > /root/.wgetrc \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      debootstrap \
      debhelper \
      dpkg-dev \
      fakeroot \
      dosfstools \
      file \
      gnupg \
      grub-common \
      grub-pc-bin \
      grub-efi-amd64-bin \
      jq \
      mtools \
      python3 \
      python3-yaml \
      rsync \
      squashfs-tools \
      syslinux-common \
      isolinux \
      ubuntu-keyring \
      xorriso \
      xz-utils \
      zstd \
      zsync \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /work/build
