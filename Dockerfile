FROM ubuntu:26.04
RUN apt-get update && apt-get install -y --no-install-recommends mmdebstrap e2fsprogs cpio gzip python3 ca-certificates curl gnupg busybox-static gcc libc6-dev android-sdk-libsparse-utils && rm -rf /var/lib/apt/lists/*
