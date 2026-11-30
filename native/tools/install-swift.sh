#!/bin/bash
# Installs the Swift 6.0.3 toolchain for Ubuntu 24.04 at the path CLAUDE.md uses; does nothing when it is already there.
set -euo pipefail
T=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04
if [ -x "$T/usr/bin/swift" ]; then "$T/usr/bin/swift" --version; exit 0; fi
apt-get update -q && apt-get install -y -q binutils git gnupg2 libc6-dev libcurl4-openssl-dev libedit2 libgcc-13-dev libpython3-dev libsqlite3-0 libstdc++-13-dev libxml2-dev libncurses-dev libz3-dev pkg-config tzdata unzip zlib1g-dev
mkdir -p /opt/swift && curl -fsSL https://download.swift.org/swift-6.0.3-release/ubuntu2404/swift-6.0.3-RELEASE/swift-6.0.3-RELEASE-ubuntu24.04.tar.gz | tar xz -C /opt/swift
"$T/usr/bin/swift" --version
