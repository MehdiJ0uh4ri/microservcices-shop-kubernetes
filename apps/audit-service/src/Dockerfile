FROM python:3.9-slim

WORKDIR /app

# Install dependencies for psycopg2 (if needed, but binary usually works)
# RUN apt-get update && apt-get install -y libpq-dev gcc && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app.py .

RUN useradd -m -u 1001 appuser
USER appuser

EXPOSE 8080

CMD ["python", "app.py"]
