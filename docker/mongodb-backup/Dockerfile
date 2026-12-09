
# MongoDB Database Tools are included in the official MongoDB image.
FROM mongo:8.0.30-noble

USER root

# Install AWS CLI v2 using the official AWS installer.
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl unzip ca-certificates \
    && curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip" \
    && unzip -q /tmp/awscliv2.zip -d /tmp \
    && /tmp/aws/install \
    && rm -rf /tmp/aws /tmp/awscliv2.zip \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Include the automated backup script in the image.
COPY --chown=mongodb:mongodb backup.sh /usr/local/bin/backup.sh

# Make the script executable and prepare its working directory.
RUN chmod 750 /usr/local/bin/backup.sh \
    && mkdir -p /backup \
    && chown mongodb:mongodb /backup

# Run backup operations as a non-root user.
USER mongodb

WORKDIR /backup

ENTRYPOINT ["/usr/local/bin/backup.sh"]
