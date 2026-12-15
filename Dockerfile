# Guardian: Core (API + collectors) with the web UI bundled.
# Set GUARDIAN_WEB=false at runtime for a headless, API-only Core.
# -------------------------------------------------------------------
# Stage 1: build every workspace from one lockfile
FROM node:22-alpine AS builder
WORKDIR /app

COPY package.json package-lock.json ./
COPY packages/contract/package.json packages/contract/
COPY apps/core/package.json apps/core/
COPY apps/web/package.json apps/web/
RUN npm ci --no-audit --no-fund

COPY packages/contract packages/contract
COPY apps/core apps/core
COPY apps/web apps/web
RUN npm run build -w @guardian/web && npm run build -w @guardian/core

# -------------------------------------------------------------------
# Stage 2: production runner (Core's runtime dependencies only)
FROM node:22-alpine AS runner
WORKDIR /app

ENV NODE_ENV=production
ENV PORT=3001
ENV HOST=0.0.0.0

# smartmontools for physical-disk SMART health
RUN apk add --no-cache smartmontools

COPY package.json package-lock.json ./
COPY packages/contract/package.json packages/contract/
COPY apps/core/package.json apps/core/
COPY apps/web/package.json apps/web/
RUN npm ci --omit=dev -w @guardian/core --no-audit --no-fund && npm cache clean --force

COPY --from=builder /app/apps/core/dist ./apps/core/dist
COPY --from=builder /app/apps/web/dist ./apps/web/dist

RUN mkdir -p /data

EXPOSE 3001

# Cap V8 memory at 64MB to guarantee ultra-low memory footprint on tight RAM servers
CMD ["node", "--max-old-space-size=64", "apps/core/dist/index.js"]
