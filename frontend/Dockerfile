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

FROM alpine:3.24 AS map-download

# Fonts and icons for assets/map/style_*.json, served by us rather than github.io.
ARG MAP_ASSETS_COMMIT=028c18f713baecad011301ff7a69acc39bcc2ae7
ARG MAP_ASSETS_SHA256=57e40e8c512bd8042d0a3a251f19d0d1c8523ad963c666c3c6643bada4dc92d0

RUN wget -qO /assets.tar.gz https://github.com/protomaps/basemaps-assets/archive/${MAP_ASSETS_COMMIT}.tar.gz \
    && echo "${MAP_ASSETS_SHA256}  /assets.tar.gz" | sha256sum -c - \
    && mkdir -p /map/fonts /map/sprites/v4 \
    && tar xzf /assets.tar.gz -C /tmp \
    && cd /tmp/basemaps-assets-${MAP_ASSETS_COMMIT} \
    && cp -r "fonts/Noto Sans Regular" "fonts/Noto Sans Medium" "fonts/Noto Sans Italic" /map/fonts/ \
    && cp sprites/v4/light* /map/sprites/v4/

# Also exported on its own for the dev map server (`task map:setup`).
FROM scratch AS map-assets
COPY --from=map-download /map /

FROM nginx:alpine

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder /app/build/web /usr/share/nginx/html
COPY --from=map-assets / /usr/share/nginx/html/map

EXPOSE 80
