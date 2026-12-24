# Start from the official Jenkins LTS image with Java 21.
FROM jenkins/jenkins:lts-jdk21

# Temporarily use root to install system-level tools.
USER root

# Install utilities required for downloading and extracting CLI binaries.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        tar \
    && rm -rf /var/lib/apt/lists/*

# Install the official Docker CLI binary.
# This is only the client; Docker Desktop provides the Docker daemon.
RUN curl -fsSL \
        https://download.docker.com/linux/static/stable/x86_64/docker-29.6.1.tgz \
        -o /tmp/docker.tgz \
    && tar -xzf /tmp/docker.tgz -C /tmp \
    && install -m 0755 /tmp/docker/docker /usr/local/bin/docker \
    && rm -rf /tmp/docker /tmp/docker.tgz

# Install kubectl for Kubernetes deployment operations.
RUN curl -fsSLo /usr/local/bin/kubectl \
    https://dl.k8s.io/release/v1.37.0/bin/linux/amd64/kubectl \
    && chmod +x /usr/local/bin/kubectl

# Install KIND CLI for loading images into the local KIND cluster.
RUN curl -fsSLo /usr/local/bin/kind \
    https://kind.sigs.k8s.io/dl/v0.32.0/kind-linux-amd64 \
    && chmod +x /usr/local/bin/kind

# Allow Jenkins to access the Docker socket, which is mounted with GID 0.
# Docker socket access is privileged and must only be used with trusted jobs.
RUN usermod -aG 0 jenkins

# Run Jenkins using its standard non-root user.
USER jenkins
