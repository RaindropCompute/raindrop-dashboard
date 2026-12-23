FROM node:22.23.4-bookworm-slim@sha256:5ec23b7c622b00547753bc6ffd78085dd868a68aeb41c8e0a1418f033e13d96d AS base
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get upgrade -y \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*

FROM base AS build
RUN corepack enable
WORKDIR /opt/app
COPY .yarn .yarn
COPY .yarnrc.yml package.json yarn.lock ./
RUN yarn --immutable
COPY . .
ENV NEXT_TELEMETRY_DISABLED=1
RUN yarn build \
    && yarn workspaces focus --production \
    && rm -rf .next/cache \
    && grep -E '^NEXT_PUBLIC_(API_BASE_URL|CLERK_PUBLISHABLE_KEY)=' .env.local > .env.runtime

FROM base AS runtime
# The service only runs node; keep the package-manager toolchain out of production.
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack /opt/yarn-* \
    && rm -f /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
             /usr/local/bin/yarn /usr/local/bin/yarnpkg
ENV NODE_ENV=production NEXT_TELEMETRY_DISABLED=1
WORKDIR /opt/app
COPY --from=build /opt/app/package.json /opt/app/next.config.mjs ./
COPY --from=build /opt/app/node_modules ./node_modules
COPY --from=build /opt/app/.next ./.next
# Jenkins writes only these public build-time settings; keep them available
# to server-rendered pages without retaining the rest of the build context.
COPY --from=build /opt/app/.env.runtime ./.env.local
COPY --from=build /opt/app/public ./public
ENTRYPOINT ["node", "node_modules/next/dist/bin/next", "start"]
