
# Stage 1: Install production dependencies
FROM node:22-alpine AS dependencies

WORKDIR /app

# Copy root dependency manifests
COPY package*.json ./

# Install production dependencies only
RUN npm ci --omit=dev


# Stage 2: Production API server
FROM node:22-alpine AS production

WORKDIR /app

# Production environment
ENV NODE_ENV=production
ENV PORT=8000

# Copy dependencies with non-root ownership
COPY --from=dependencies --chown=node:node /app/node_modules ./node_modules

# Copy root package metadata
COPY --chown=node:node package*.json ./

# Copy backend application source
COPY --chown=node:node backend/ ./backend/

# Copy DeployOps-owned API entrypoint
COPY --chown=node:node backend-entrypoint.js ./backend-entrypoint.js

# Run application as non-root user
USER node

# Expose API port
EXPOSE 8000

# Docker health monitoring
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:8000/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"

# Start API server
CMD ["node", "backend-entrypoint.js"]
