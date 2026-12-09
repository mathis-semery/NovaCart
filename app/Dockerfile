FROM python:3.12.7-slim AS builder
RUN python -m venv /venv
COPY requirements.txt .
RUN /venv/bin/pip install -r requirements.txt

FROM python:3.12.7-slim
ENV PATH="/venv/bin:$PATH"
RUN useradd appuser
COPY --from=builder /venv /venv
WORKDIR /app
COPY src/ .
USER appuser
EXPOSE 5000
HEALTHCHECK --interval=10s --timeout=3s --start-period=10s CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:5000/health')"
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "app:app"]
