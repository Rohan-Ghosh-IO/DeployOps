#!/usr/bin/env bash
set -euo pipefail

# Resolve the Jenkins workspace and application source directories.
WORKSPACE="${1:-$(pwd)}"
SOURCE="${WORKSPACE}/career-canvas-source"
CONTEXT="${WORKSPACE}/.build-context"
DOCKER_FILES="${WORKSPACE}/docker/career-canvas"

echo "Preparing Career Canvas Docker build context..."

# Ensure the required source files exist.
for file in package.json package-lock.json backend/index.js \
            frontend/package.json frontend/package-lock.json; do
    if [[ ! -f "${SOURCE}/${file}" ]]; then
        echo "Required file missing: ${file}"
        exit 1
    fi
done

# Recreate the temporary build context.
rm -rf "${CONTEXT}"
mkdir -p "${CONTEXT}"

# Copy application manifests and source, excluding local dependencies and secrets.
cp "${SOURCE}/package.json" "${SOURCE}/package-lock.json" "${CONTEXT}/"

for directory in backend frontend; do
    mkdir -p "${CONTEXT}/${directory}"

    tar -C "${SOURCE}/${directory}" \
        --exclude=node_modules \
        --exclude=.git \
        --exclude=dist \
        --exclude='.env*' \
        --exclude='*.log' \
        -cf - . | tar -C "${CONTEXT}/${directory}" -xf -
done

# Add DeployOps-managed Docker configuration files.
cp "${DOCKER_FILES}/backend-entrypoint.js" "${CONTEXT}/"
cp "${DOCKER_FILES}/.dockerignore" "${CONTEXT}/"
cp "${DOCKER_FILES}/nginx.conf" "${CONTEXT}/"

echo "Docker build context prepared successfully."
