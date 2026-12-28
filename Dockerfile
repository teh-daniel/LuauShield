
FROM debian:bookworm-slim AS luau-build

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake git ca-certificates \
    && update-ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/luau

RUN git clone --depth 1 https://github.com/luau-lang/luau.git . \
    && cmake -S . -B build \
       -DCMAKE_BUILD_TYPE=Release \
       -DLUAU_BUILD_TESTS=OFF \
    && cmake --build build --target Luau.Compile.CLI -j2 \
    && cp build/luau-compile /usr/local/bin/luau-compile

FROM node:20-bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends unzip \
    && rm -rf /var/lib/apt/lists/*

COPY --from=luau-build /usr/local/bin/luau-compile /usr/local/bin/luau-compile

WORKDIR /app

COPY LuauShield-Android.zip /tmp/LuauShield-Android.zip

RUN unzip -q /tmp/LuauShield-Android.zip -d /app \
    && rm /tmp/LuauShield-Android.zip

WORKDIR /app/LuauShield

RUN npm install \
    && npm run build --workspace @luaushield/api

ENV NODE_ENV=production

CMD ["npm", "run", "start", "--workspace", "@luaushield/api"]
