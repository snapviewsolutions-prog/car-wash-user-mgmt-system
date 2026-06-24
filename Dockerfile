# Car Wash API — production image (linux/arm64 for t4g.micro, linux/amd64 also supported).
# Build: docker buildx build --platform linux/arm64 -t carwash-api:local .

FROM node:20-bookworm-slim AS build

WORKDIR /app

COPY package.json package-lock.json tsconfig.base.json ./
COPY packages/shared/package.json packages/shared/
COPY packages/api/package.json packages/api/

RUN npm ci --workspace @carwash/shared --workspace @carwash/api --include-workspace-root --ignore-scripts

COPY packages/shared packages/shared
COPY packages/api packages/api

RUN npm run build --workspace @carwash/shared --workspace @carwash/api \
  && npm prune --omit=dev

FROM node:20-bookworm-slim AS runtime

WORKDIR /app

ENV NODE_ENV=production \
    PORT=3000

RUN apt-get update \
  && apt-get install -y --no-install-recommends curl \
  && rm -rf /var/lib/apt/lists/*

COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/packages/shared ./packages/shared
COPY --from=build /app/packages/api ./packages/api
COPY package.json package-lock.json ./

WORKDIR /app/packages/api

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=5s --start-period=40s --retries=3 \
  CMD curl -fsS "http://127.0.0.1:${PORT}/api/v1/health" || exit 1

CMD ["node", "dist/server.js"]
