# The checked-in web bundle is built from lib/ by scripts/build_web.sh.
# Judges need only Docker; no Flutter SDK, secret keys or build-time downloads.
FROM python:3.12-slim-trixie
WORKDIR /app
RUN groupadd --gid 10001 kirana && useradd --uid 10001 --gid kirana --create-home kirana \
    && mkdir -p /app/data && chown kirana:kirana /app/data
COPY web_dist /app/build/web
COPY server/app.py /app/server/app.py
RUN test -f /app/build/web/index.html
USER kirana
ENV PORT=8080 DATABASE_PATH=/app/data/kirana.sqlite3 PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s CMD python3 -c "import urllib.request; urllib.request.urlopen('http://localhost:8080/api/health')" || exit 1
CMD ["python3", "server/app.py"]
