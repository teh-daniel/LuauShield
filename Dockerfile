
FROM debian:bookworm-slim AS luau-build

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    git \
    cmake \
    make \
    g++ \
    && update-ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp

RUN git clone --depth 1 https://github.com/luau-lang/luau.git \
    && cmake -S luau -B luau/build \
        -DCMAKE_BUILD_TYPE=Release \
        -DLUAU_BUILD_CLI=ON \
        -DLUAU_BUILD_TESTS=OFF \
    && cmake --build luau/build --target Luau.Compile.CLI -j2 \
    && find luau/build -type f -name 'luau-compile' \
        -exec cp {} /usr/local/bin/luau-compile \; \
    && test -x /usr/local/bin/luau-compile

FROM node:20-bookworm-slim AS api-build

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    unzip \
    && update-ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY --from=luau-build /usr/local/bin/luau-compile /usr/local/bin/luau-compile

WORKDIR /app

COPY LuauShield-Android.zip /tmp/LuauShield-Android.zip

RUN unzip -q /tmp/LuauShield-Android.zip -d /app \
    && rm /tmp/LuauShield-Android.zip

RUN set -eu; \
    PROJECT_ROOT="$(find /app -maxdepth 6 -type f -name package.json \
      -exec sh -c 'grep -Eq "\"workspaces\"[[:space:]]*:" "$1" && dirname "$1"' _ {} \; \
      | head -n 1)"; \
    if [ -z "$PROJECT_ROOT" ]; then \
      echo "ERROR: Root package.json with workspaces was not found"; \
      find /app -maxdepth 6 -name package.json -print; \
      exit 1; \
    fi; \
    echo "$PROJECT_ROOT" > /tmp/project-root; \
    echo "Project root: $PROJECT_ROOT"

RUN set -eu; \
    PROJECT_ROOT="$(cat /tmp/project-root)"; \
    cd "$PROJECT_ROOT"; \
    npm install; \
    npm run build --workspace @luaushield/api

FROM node:20-bookworm-slim AS runtime

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    && update-ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=api-build /app /app
COPY --from=api-build /tmp/project-root /tmp/project-root
COPY --from=api-build /usr/local/bin/luau-compile /usr/local/bin/luau-compile

ENV NODE_ENV=production
ENV PORT=3000

RUN set -eu; \
    PROJECT_ROOT="$(cat /tmp/project-root)"; \
    test -f "$PROJECT_ROOT/package.json"; \
    test -f "$PROJECT_ROOT/apps/api/package.json"; \
    test -x /usr/local/bin/luau-compile

CMD ["sh", "-c", "PROJECT_ROOT=$(cat /tmp/project-root) && cd \"$PROJECT_ROOT\" && npm run start --workspace @luaushield/api"]
