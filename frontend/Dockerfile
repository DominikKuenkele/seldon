# The image from ci/flutter-android/Dockerfile, so web and Android build with the same Flutter.
ARG FLUTTER_IMAGE

FROM ${FLUTTER_IMAGE} AS builder

ARG API_URL

WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

COPY . .
RUN dart run sqflite_common_ffi_web:setup \
    && flutter build web --release --no-web-resources-cdn --dart-define=API_URL=${API_URL:?build arg API_URL is required}

FROM nginx:alpine

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder /app/build/web /usr/share/nginx/html

EXPOSE 80
