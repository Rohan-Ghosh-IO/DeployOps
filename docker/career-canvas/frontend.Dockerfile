
# Stage 1: Build React application
FROM node:22-alpine AS builder

WORKDIR /app

# Copy dependency manifests
COPY frontend/package*.json ./

# Install exact dependencies
RUN npm ci

# Copy frontend source
COPY frontend/ ./

# Build-time API endpoint
ARG VITE_API_BASE_URL
ENV VITE_API_BASE_URL=${VITE_API_BASE_URL}

# Generate production assets
RUN npm run build


# Stage 2: Serve application using non-root Nginx
FROM nginxinc/nginx-unprivileged:alpine AS production

# Nginx unprivileged image listens on port 8080
COPY --from=nginxconfig nginx.conf /etc/nginx/conf.d/default.conf

# Copy React production build
COPY --from=builder /app/dist /usr/share/nginx/html

# Application runs on unprivileged port
EXPOSE 8080

# Container health check
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:8080/health || exit 1

# Start Nginx
CMD ["nginx", "-g", "daemon off;"]
