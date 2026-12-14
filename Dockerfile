FROM python:3.12-slim
WORKDIR /srv
RUN apt-get update && apt-get install -y --no-install-recommends libstdc++6 && rm -rf /var/lib/apt/lists/*
COPY backend/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app/assets/models/ app/assets/models/
COPY backend/main.py backend/main.py
COPY backend/static/ backend/static/
COPY backend/data/diseases.json backend/data/
CMD ["sh","-c","exec uvicorn backend.main:app --host 0.0.0.0 --port ${PORT:-8000}"]
