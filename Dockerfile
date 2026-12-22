# Headless dedicated Stick Kingdoms server (WebSocket on port 8080).
FROM debian:bookworm-slim

ARG GODOT_VERSION=4.7.2
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
 && curl -fsSL -o /tmp/godot.zip "https://github.com/godotengine/godot-builds/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" \
 && unzip -q /tmp/godot.zip -d /tmp \
 && mv "/tmp/Godot_v${GODOT_VERSION}-stable_linux.x86_64" /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm -rf /tmp/godot.zip /var/lib/apt/lists/* \
 && apt-get purge -y curl unzip && apt-get autoremove -y

RUN useradd --uid 1000 --create-home game && mkdir -p /data && chown game:game /data
COPY --chown=game:game . /app
USER game
# import once at build time (class cache, font) so the server starts instantly
RUN godot --headless --path /app --import >/dev/null 2>&1 || true; \
    test -f /app/.godot/global_script_class_cache.cfg

# user:// (accounts, kingdoms) lives under $XDG_DATA_HOME -> mount a volume on /data
ENV XDG_DATA_HOME=/data
EXPOSE 8080
CMD ["godot", "--headless", "--path", "/app", "--", "--server", "--websocket", "--port=8080", "--stop-file=/tmp/stop"]
