# Dream Flutter Web Client Dockerfile
FROM ghcr.io/cirruslabs/flutter:stable AS build

WORKDIR /app
COPY apps/mobile/pubspec.* ./
RUN flutter pub get

COPY apps/mobile/ ./
ARG API_BASE_URL=""
RUN flutter pub get \
    && flutter build web --release --dart-define=API_BASE_URL=${API_BASE_URL} \
    && printf '{"buildId":"%s"}\n' "$(date -u +%Y%m%dT%H%M%SZ)" > /app/build/web/version.json

FROM nginx:1.27-alpine
COPY apps/mobile/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
