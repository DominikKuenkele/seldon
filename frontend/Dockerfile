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

FROM nginx:alpine@sha256:b50897d5c7b1aa08067c3d90c5e8b3e47ec4e3c91c91446f67820228f7b41e34

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder /app/build/web /usr/share/nginx/html

EXPOSE 80
