# syntax=docker/dockerfile:1
# check=error=true

# This Dockerfile is designed for production, not development. compose.yaml runs it as the web,
# jobs, events and deliveries processes (docs/SELF-HOSTING.md); or build and run it by hand:
# docker build -t webhookhq .
# docker run -d -p 80:80 -e WHQ_APP_SECRETS='{"secret_key_base":"<value>"}' -e WHQ_APP_DATABASE='{...}' --name webhookhq webhookhq

# Make sure RUBY_VERSION matches the Ruby version in mise.toml
ARG RUBY_VERSION=4.0.9
FROM docker.io/library/ruby:$RUBY_VERSION-slim AS base

# Rails app lives here
WORKDIR /rails

# Install base packages
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y curl libjemalloc2 postgresql-client && \
    ln -s /usr/lib/$(uname -m)-linux-gnu/libjemalloc.so.2 /usr/local/lib/libjemalloc.so && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Set production environment variables and enable jemalloc for reduced memory usage and latency.
ENV TZ="UTC" \
    RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development" \
    LD_PRELOAD="/usr/local/lib/libjemalloc.so"

# Throw-away build stage to reduce size of final image
FROM base AS build

# Install packages needed to build gems
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libpq-dev libyaml-dev pkg-config xz-utils && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Install application gems
COPY vendor/* ./vendor/
COPY Gemfile Gemfile.lock ./

RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    # -j 1 disable parallel compilation to avoid a QEMU bug: https://github.com/rails/bootsnap/issues/495
    bundle exec bootsnap precompile -j 1 --gemfile

# Install Node.js (version from mise.toml) to build JavaScript and CSS with Vite.
# Official binaries, verified against the published SHA-256 checksums.
ARG NODE_VERSION=24.22.1
ENV PATH=/usr/local/node/bin:$PATH
RUN arch="$(dpkg --print-architecture | sed 's/amd64/x64/')" && \
    tarball="node-v${NODE_VERSION}-linux-${arch}.tar.xz" && \
    curl -fsSLO "https://nodejs.org/dist/v${NODE_VERSION}/${tarball}" && \
    curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/SHASUMS256.txt" | grep " ${tarball}$" | sha256sum -c - && \
    mkdir -p /usr/local/node && tar -xJf "${tarball}" -C /usr/local/node --strip-components=1 && \
    rm "${tarball}"

# Install JavaScript packages
COPY package.json package-lock.json ./
RUN npm ci

# Copy application code
COPY . .

# The ingest spool (IngestFallback), copied below owned by the app user: Docker seeds the named
# volume mounted there (ingest-spool in compose.yaml) with its owner the first time.
RUN mkdir -p tmp/ingest-spool

# Precompile bootsnap code for faster boot times.
# -j 1 disable parallel compilation to avoid a QEMU bug: https://github.com/rails/bootsnap/issues/495
RUN bundle exec bootsnap precompile -j 1 app/ lib/

# Precompiling assets for production without requiring SECRET_KEY_BASE
RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile && \
    rm -rf node_modules

# Final stage for app image
FROM base

# Run and own only the runtime files as a non-root user for security
RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash
USER 1000:1000

# Copy built artifacts: gems, application
COPY --chown=rails:rails --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --chown=rails:rails --from=build /rails /rails

# Entrypoint prepares the database.
ENTRYPOINT ["/rails/bin/docker-entrypoint"]

# Start server via Thruster by default, this can be overwritten at runtime
EXPOSE 80
CMD ["./bin/thrust", "./bin/rails", "server"]
