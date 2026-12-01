# The image from ci/flutter-android/Dockerfile, so web and Android build with the same Flutter.
ARG FLUTTER_IMAGE

FROM ${FLUTTER_IMAGE} AS builder

# Empty: the web app calls the server it is served from.
ARG API_URL=

WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

COPY . .
RUN dart run sqflite_common_ffi_web:setup \
    && flutter build web --release --no-web-resources-cdn --dart-define=API_URL=${API_URL} \
    && for reserved in api map tiles .well-known; do \
         test ! -e "build/web/$reserved" \
           || { echo "build/web/$reserved is unreachable: /$reserved/ goes to another service" >&2; exit 1; }; \
       done

FROM nginx:alpine@sha256:7fc0fb4af7bf006aeb31aea88069976060f8f0a0a86b667126742cc17f4e31ae

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder /app/build/web /usr/share/nginx/html

EXPOSE 80
