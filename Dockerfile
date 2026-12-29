
# Stage 1: Build Luau compiler
FROM debian:bookworm-slim AS luau-build

RUN apt-get update && apt-get install -y --no-install-recommends \
    git cmake make g++ \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /tmp

RUN git clone --depth 1 https://github.com/luau-lang/luau.git \
    && cmake -S luau -B luau/build \
       -DCMAKE_BUILD_TYPE=Release \
       -DLUAU_BUILD_CLI=ON \
       -DLUAU_BUILD_TESTS=OFF \
    && cmake --build luau/build --target Luau.Compile.CLI -j2 \
    && find luau/build -type f -name 'luau-compile' -exec cp {} /usr/local/bin/luau-compile \;

# Stage 2: Build API
FROM node:20-bookworm-slim AS api-build

RUN apt-get update && apt-get install -y --no-install-recommends unzip \
    && rm -rf /var/lib/apt/lists/*

COPY --from=luau-build /usr/local/bin/luau-compile /usr/local/bin/luau-compile

WORKDIR /app

COPY LuauShield-Android.zip /tmp/LuauShield-Android.zip

RUN unzip -q /tmp/LuauShield-Android.zip -d /app \
    && rm /tmp/LuauShield-Android.zip

# Find the actual project root containing the workspace package.json
RUN PROJECT_ROOT="$(find /app -maxdepth 5 -type f -name package.json \
    -exec sh -c 'grep -q "\"workspaces\"" "$1" && echo "${1%/package.json}"' _ {} \; \
    | head -n 1)" \
    && if [ -z "$PROJECT_ROOT" ]; then \
         echo "ERROR: Cannot find root package.json with workspaces"; \
         find /app -maxdepth 5 -type f -name package.json -print; \
         exit 1; \
       fi \
    && echo "$PROJECT_ROOT" > /tmp/project-root

RUN PROJECT_ROOT="$(cat /tmp/project-root)" \
    && echo "Building project at: $PROJECT_ROOT" \
    && cd "$PROJECT_ROOT" \
    && npm install \
    && npm run build --workspace @luaushield/api

# Stage 3: Runtime
FROM node:20-bookworm-slim AS runtime

RUN apt-get update && apt-get install -y --no-install-recommends \
    unzip \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=api-build /tmp/project-root /tmp/project-root
COPY --from=api-build /app /app
COPY --from=api-build /usr/local/bin/luau-compile /usr/local/bin/luau-compile

RUN PROJECT_ROOT="$(cat /tmp/project-root)" \
    && echo "Runtime project: $PROJECT_ROOT" \
    && test -f "$PROJECT_ROOT/apps/api/package.json"

WORKDIR /app

ENV NODE_ENV=production
ENV PORT=3000

CMD ["sh", "-c", "PROJECT_ROOT=$(cat /tmp/project-root) && cd \"$PROJECT_ROOT\" && npm run start --workspace @luaushield/api"]
