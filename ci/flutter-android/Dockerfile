FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0

ARG FLUTTER_VERSION
ARG ANDROID_CMDLINE_TOOLS=16111833
# Flutter's defaults (compileSdkVersion, ndkVersion in its FlutterExtension.kt).
ARG ANDROID_PLATFORM=36
ARG ANDROID_NDK=28.2.13676358

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates curl git unzip xz-utils openjdk-21-jdk-headless \
    && rm -rf /var/lib/apt/lists/*

ENV ANDROID_HOME=/opt/android-sdk
# F-Droid's srclib path, like the app's build path (see build_android), so nothing
# path-dependent differs between our APK and F-Droid's.
ENV FLUTTER_ROOT=/home/vagrant/build/srclib/flutter
ENV PATH=$FLUTTER_ROOT/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH

RUN curl -fsSL -o /tmp/tools.zip "https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_CMDLINE_TOOLS}_latest.zip" \
    && mkdir -p "$ANDROID_HOME/cmdline-tools" \
    && unzip -q /tmp/tools.zip -d "$ANDROID_HOME/cmdline-tools" \
    && mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest" \
    && rm /tmp/tools.zip \
    && yes | sdkmanager --licenses > /dev/null \
    && sdkmanager "platform-tools" "platforms;android-$ANDROID_PLATFORM" "ndk;$ANDROID_NDK" > /dev/null

# Flutter's downloads carry owner ids beyond the 65536 that rootless Docker maps.
ENV TAR_OPTIONS=--no-same-owner

RUN git clone --depth 1 --branch "${FLUTTER_VERSION:?build arg FLUTTER_VERSION is required}" https://github.com/flutter/flutter.git "$FLUTTER_ROOT" \
    && flutter config --no-analytics --no-cli-animations \
    && flutter precache --android --web \
    && dart --disable-analytics
