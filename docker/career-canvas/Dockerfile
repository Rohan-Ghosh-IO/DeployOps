
# Stage 1: Build the React frontend
FROM node:22-alpine AS frontend-build

# Set the working directory inside the container
WORKDIR /app/frontend

# Copy frontend dependency manifests first
COPY frontend/package*.json ./

# Install frontend dependencies
RUN npm ci

# Copy frontend source code
COPY frontend/ ./

# Build the production frontend
ARG VITE_API_BASE_URL
ENV VITE_API_BASE_URL=$VITE_API_BASE_URL

RUN npm run build



# Stage 2: Production backend
FROM node:22-alpine AS production

# Set the application working directory
WORKDIR /app

# Copy backend dependency manifests
COPY package*.json ./

# Install production dependencies only
RUN npm ci --omit=dev

# Copy backend application source
COPY backend/ ./backend/

# Copy compiled frontend from the build stage
COPY --from=frontend-build /app/frontend/dist ./frontend/dist

# Set production environment
ENV NODE_ENV=production

# Application port
EXPOSE 8000

# Start the Express backend
CMD ["node", "backend/index.js"]
