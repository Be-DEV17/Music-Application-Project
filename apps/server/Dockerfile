# Dream Dart HTTP Server Dockerfile
FROM dart:3.14.0 AS build

WORKDIR /app
COPY apps/server/pubspec.* ./
RUN dart pub get

COPY apps/server/ ./
RUN dart compile exe bin/server.dart -o /app/bin/dream_server

FROM alpine:3.20
RUN apk add --no-cache ca-certificates wget libstdc++
WORKDIR /app
COPY --from=build /app/bin/dream_server /app/dream_server

EXPOSE 8080
ENV PORT=8080
CMD ["/app/dream_server"]
