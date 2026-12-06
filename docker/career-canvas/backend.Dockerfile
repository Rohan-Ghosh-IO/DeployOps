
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

ENV NODE_ENV=production
ENV PORT=8000

# Copy production dependencies
COPY --from=dependencies /app/node_modules ./node_modules

# Copy root package metadata
COPY package*.json ./

# Copy existing backend source
COPY backend/ ./backend/

# Copy DeployOps-owned API entrypoint
COPY backend-entrypoint.js ./backend-entrypoint.js

EXPOSE 8000

# Start API-only Express server
CMD ["node", "backend-entrypoint.js"]
