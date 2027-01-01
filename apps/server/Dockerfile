# Dream Dart HTTP Server Dockerfile (with FFmpeg multi-bitrate audio worker)
FROM dart:stable AS build

WORKDIR /app
COPY apps/server/pubspec.* ./
RUN dart pub get

COPY apps/server/ ./
RUN dart pub get && mkdir -p /app/bin && dart compile exe bin/server.dart -o /app/bin/dream_server

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates wget ffmpeg && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /app/bin/dream_server /app/dream_server

EXPOSE 8080
ENV PORT=8080
CMD ["/app/dream_server"]
