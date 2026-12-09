
#!/usr/bin/env bash
set -Eeuo pipefail

# --------------------------------------------------
# DeployOps - MongoDB automated backup
# --------------------------------------------------

BACKUP_DIR="/backup"
SECRETS_DIR="/mnt/secrets-store"
CONFIG_FILE="/tmp/mongodump-config.yml"

S3_BUCKET="deployops-mongodb-backups-240071959710"
S3_PREFIX="mongodb"

TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP_FILE="mongodb-${TIMESTAMP}.archive.gz"
BACKUP_PATH="${BACKUP_DIR}/${BACKUP_FILE}"

# MongoDB replica-set connection.
MONGODB_USERNAME="$(cat "${SECRETS_DIR}/username")"
MONGODB_PASSWORD="$(cat "${SECRETS_DIR}/password")"

MONGODB_HOST="rs0/mongodb-0.mongodb-headless.mongodb.svc.cluster.local:27017,mongodb-1.mongodb-headless.mongodb.svc.cluster.local:27017,mongodb-2.mongodb-headless.mongodb.svc.cluster.local:27017"

# Restrict temporary files to the container user.
umask 077
mkdir -p "${BACKUP_DIR}"

# Always remove temporary credentials and local archive.
cleanup() {
  rm -f "${CONFIG_FILE}" "${BACKUP_PATH}"
}
trap cleanup EXIT

# Safely escape single quotes for YAML.
PASSWORD_YAML="$(printf '%s' "${MONGODB_PASSWORD}" | sed "s/'/''/g")"

# MongoDB Database Tools configuration keeps the password
# out of mongodump command-line arguments.
printf "password: '%s'\n" "${PASSWORD_YAML}" > "${CONFIG_FILE}"
chmod 600 "${CONFIG_FILE}"

unset MONGODB_PASSWORD PASSWORD_YAML

echo "Starting MongoDB backup: ${BACKUP_FILE}"

# Dump the replica set, preferring a secondary member.
mongodump \
  --config="${CONFIG_FILE}" \
  --host="${MONGODB_HOST}" \
  --username="${MONGODB_USERNAME}" \
  --authenticationDatabase=admin \
  --readPreference=secondaryPreferred \
  --archive="${BACKUP_PATH}" \
  --gzip

echo "MongoDB dump completed."

# Upload backup to the private S3 bucket.
aws s3 cp \
  "${BACKUP_PATH}" \
  "s3://${S3_BUCKET}/${S3_PREFIX}/${BACKUP_FILE}" \
  --sse AES256

echo "S3 upload completed."

# Confirm the object exists and retrieve its metadata.
aws s3api head-object \
  --bucket "${S3_BUCKET}" \
  --key "${S3_PREFIX}/${BACKUP_FILE}" \
  > /dev/null

echo "S3 backup verification successful."
echo "Backup completed: ${BACKUP_FILE}"
