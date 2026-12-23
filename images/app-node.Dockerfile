# The tag is written out in full because Dependabot can't update one built from an ARG.
FROM node:26.15.1-bookworm-slim AS base

WORKDIR /app


FROM base AS builder

# Dependabot doesn't track this version. Update it by hand.
ARG PNPM_VERSION=12.30.1

ENV PNPM_HOME=/pnpm
ENV PATH="${PNPM_HOME}:${PATH}"

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates git \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g "pnpm@${PNPM_VERSION}" \
    && npm cache clean --force \
    && pnpm --version


FROM base AS runtime

ENV NODE_ENV=production

# Runs in each app's build. The Sentry server config reads this when the app starts.
ONBUILD ARG ENV=production
ONBUILD ENV NUXT_PUBLIC_ENVIRONMENT=$ENV

USER node

EXPOSE 3000
