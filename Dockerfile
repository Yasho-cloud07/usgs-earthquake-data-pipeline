FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PYTHONPATH=/app/src \
    DBT_SEND_ANONYMOUS_USAGE_STATS=false

RUN apt-get update && apt-get install -y --no-install-recommends make \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

# Runs as a non-root user; no credentials or tokens are baked into the image.
RUN useradd --create-home ql && chown -R ql:ql /app
USER ql

# Default: offline checks. Override the command for live runs (see docker-compose.yml).
CMD ["make", "VENV=/usr/local", "test", "scorecard"]
