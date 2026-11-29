FROM python:3.14.7-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_ENV=production
WORKDIR /app
COPY requirements.txt requirements.lock ./
RUN pip install --no-cache-dir --disable-pip-version-check -r requirements.lock \
    && pip check \
    && useradd --uid 10001 --create-home appuser

# Allowlist only: never COPY the project, .env, SQL, tests or backup archives.
COPY app.py database.py admin_content.py review_content.py production.py public_images.py recognition_access.py auth_rate_limit.py heritage_content.py landmark_catalog.py recognition_v3.py place_suggestions.py google_ratings.py gunicorn.conf.py ./
COPY public_place_assets/ ./public_place_assets/
USER appuser
CMD ["gunicorn", "--config", "gunicorn.conf.py", "app:app"]
