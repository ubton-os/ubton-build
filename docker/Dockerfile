# syntax=docker/dockerfile:1
ARG UBUNTU_BASE=ubuntu:24.04
FROM ${UBUNTU_BASE}

ENV DEBIAN_FRONTEND=noninteractive
ENV LC_ALL=C
ENV LANG=C

RUN apt-get update \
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
