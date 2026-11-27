# syntax=docker/dockerfile:1
#
# OpenProject image with the openproject-critical_path plugin.
#
# Build from the REPOSITORY ROOT (the plugin source is the build context):
#
#   docker build -f docker/Dockerfile -t openproject-cp:17 .
#
# Pin the base image for reproducible builds, e.g.:
#   --build-arg OP_BASE=openproject/openproject:17.9.8
#   --build-arg OP_BASE=openproject/openproject@sha256:<digest>
#
# Use the FULL image (not "-slim"): the frontend must be recompiled and the
# slim image does not contain the build tooling.
ARG OP_BASE=openproject/openproject:17
FROM ${OP_BASE}

# Plugin source (filtered by .dockerignore) and the Gemfile declaring it.
COPY --chown=app:app . /app/vendor/plugins/openproject-critical_path
COPY docker/Gemfile.plugins /app/Gemfile.plugins

RUN bundle config unset deployment && bundle install && bundle config set deployment 'true'

# Recompile the frontend so that the plugin's Angular module is included.
#
# Two pitfalls of the official images (OpenProject 17.x) are handled here:
#  1. config/frontend_assets.manifest.json already exists, so
#     precompile-assets.sh would answer "Assets have already been precompiled.
#     Reusing." and skip the plugin -> the manifest is removed first.
#  2. db/schema_cache.* is generated AFTER the official asset compilation; Rails
#     cannot read it with the fake "nulldb" database used while compiling
#     ("undefined class/module ActiveRecord::ConnectionAdapters::PostgreSQL::")
#     -> it is moved aside during compilation and restored afterwards (the plugin
#     has no migration, so the cache stays valid).
#
# DOCKER=1 makes the official script clean node_modules and caches afterwards.
# The Angular production build needs a lot of memory (4 GB minimum).
ENV NODE_OPTIONS=--max-old-space-size=6144
RUN set -eux; \
    mkdir -p /tmp/schema-cache-bak; \
    for f in db/schema_cache.*; do \
      if [ -e "$f" ]; then mv "$f" /tmp/schema-cache-bak/; fi; \
    done; \
    rm -f config/frontend_assets.manifest.json; \
    DOCKER=1 ./docker/prod/setup/precompile-assets.sh; \
    for f in /tmp/schema-cache-bak/*; do \
      if [ -e "$f" ]; then mv "$f" db/; fi; \
    done; \
    rm -rf /tmp/schema-cache-bak; \
    test -f config/frontend_assets.manifest.json; \
    grep -rqsF "op-critical-path-toggle" public/assets
