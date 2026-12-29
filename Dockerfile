
FROM debian:bookworm-slim AS luau-build

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates git cmake make g++ \
    && update-ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp

RUN git clone --depth 1 https://github.com/luau-lang/luau.git \
    && cmake -S luau -B luau/build \
        -DCMAKE_BUILD_TYPE=Release \
        -DLUAU_BUILD_CLI=ON \
        -DLUAU_BUILD_TESTS=OFF \
    && cmake --build luau/build --target Luau.Compile.CLI -j2 \
    && find luau/build -type f -name luau-compile \
        -exec cp {} /usr/local/bin/luau-compile \; \
    && test -x /usr/local/bin/luau-compile

FROM node:20-bookworm-slim AS api-build

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates unzip \
    && update-ca-certificates \
    && rm -rf /var/lib/apt/lists/*

COPY --from=luau-build /usr/local/bin/luau-compile /usr/local/bin/luau-compile

WORKDIR /app

COPY LuauShield-Android.zip /tmp/LuauShield-Android.zip

RUN unzip -q /tmp/LuauShield-Android.zip -d /app \
    && rm /tmp/LuauShield-Android.zip

RUN set -eu; \
    API_PACKAGE="$(find /app -type f -path '*/apps/api/package.json' -print -quit)"; \
    if [ -z "$API_PACKAGE" ]; then \
        echo "ERROR: apps/api/package.json not found"; \
        echo "Files found:"; \
        find /app -name package.json -print; \
        exit 1; \
    fi; \
    API_DIR="$(dirname "$API_PACKAGE")"; \
    echo "$API_DIR" > /tmp/api-dir; \
    echo "API directory: $API_DIR"; \
    cd "$API_DIR"; \
    npm install --workspaces=false; \
    npm run build

FROM node:20-bookworm-slim AS runtime

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    && update-ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=api-build /app /app
COPY --from=api-build /tmp/api-dir /tmp/api-dir
COPY --from=api-build /usr/local/bin/luau-compile /usr/local/bin/luau-compile

ENV NODE_ENV=production
ENV PORT=3000

RUN set -eu; \
    API_DIR="$(cat /tmp/api-dir)"; \
    test -f "$API_DIR/package.json"; \
    test -f "$API_DIR/dist/server.js"; \
    test -x /usr/local/bin/luau-compile

CMD ["sh", "-c", "API_DIR=$(cat /tmp/api-dir) && cd \"$API_DIR\" && npm run start"]
