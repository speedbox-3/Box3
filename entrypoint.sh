#!/bin/sh
# Starts the self-hosted Local Bot API server (if TELEGRAM_API_ID /
# TELEGRAM_API_HASH are set) before starting the bot, so bot.py can talk
# to it on 127.0.0.1:8081 instead of the 20MB-download-limited
# api.telegram.org. Without those two env vars, this just runs the bot
# against the normal cloud API, unchanged from before.
set -e

if [ -n "$TELEGRAM_API_ID" ] && [ -n "$TELEGRAM_API_HASH" ]; then
    echo "entrypoint: starting Local Bot API server..."
    mkdir -p /app/tdlib-data

    telegram-bot-api \
        --api-id="$TELEGRAM_API_ID" \
        --api-hash="$TELEGRAM_API_HASH" \
        --local \
        --dir=/app/tdlib-data \
        --temp-dir=/tmp \
        --http-port=8081 \
        >/app/logs/telegram-bot-api.log 2>&1 &

    # Wait (up to ~30s) for the local server to accept connections before
    # handing off to the bot, instead of racing it on a fixed sleep.
    i=0
    until curl -s -o /dev/null "http://127.0.0.1:8081/" || [ "$i" -ge 30 ]; do
        i=$((i + 1))
        sleep 1
    done

    if curl -s -o /dev/null "http://127.0.0.1:8081/"; then
        echo "entrypoint: Local Bot API server is up."
    else
        # bot.py switches to the local API purely because these two env
        # vars are set - it has no fallback if the server never actually
        # came up. Fail loudly here instead of handing off to a bot that
        # can never reach Telegram.
        echo "entrypoint: ERROR - Local Bot API server did not come up within 30s." >&2
        echo "entrypoint: last output from telegram-bot-api:" >&2
        tail -n 50 /app/logs/telegram-bot-api.log >&2 2>/dev/null || true
        exit 1
    fi
else
    echo "entrypoint: TELEGRAM_API_ID/TELEGRAM_API_HASH not set - using Telegram's cloud Bot API (20MB download cap)."
fi

exec python3 bot.py
