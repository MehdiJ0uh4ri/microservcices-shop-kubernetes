FROM debian:bookworm-slim

# Install Tesseract OCR and Python (runs as root by default on debian)
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        tesseract-ocr \
        python3 python3-pip python3-venv && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

ENV VIRTUAL_ENV=/opt/venv
RUN python3 -m venv $VIRTUAL_ENV
ENV PATH="$VIRTUAL_ENV/bin:$PATH"

COPY requirements.txt .
RUN pip3 install --no-cache-dir -r requirements.txt

COPY app.py .

RUN useradd -m -u 1001 appuser && chown -R appuser:appuser /app /opt/venv
USER appuser

EXPOSE 5000

ENTRYPOINT ["python3", "app.py"]
