# syntax=docker/dockerfile:1
FROM python:3.11-slim

WORKDIR /app

# libgomp1 is needed at runtime by faiss-cpu / torch (OpenMP); curl is
# handy for the healthcheck below. Kept minimal on purpose.
RUN apt-get update && apt-get install -y --no-install-recommends \
        libgomp1 \
        curl \
    && rm -rf /var/lib/apt/lists/*

# Install deps first so this layer is cached across rebuilds unless
# requirements.txt actually changes (source code changes won't bust it).
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Now the actual source.
COPY app.py backend.py ./

# chatbot.db (thread history), llm_cache.db, tool_cache/, and faiss_index/
# are all runtime-generated state -- mount these as volumes so they
# persist across container restarts/rebuilds instead of living only
# inside the (disposable) container filesystem. See docker run example
# below.
VOLUME ["/app/faiss_index", "/app/tool_cache"]

EXPOSE 8501

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD curl -f http://localhost:8501/_stcore/health || exit 1

# --server.address=0.0.0.0 is required inside a container -- Streamlit's
# default (localhost) would make it unreachable from outside the container.
ENTRYPOINT ["streamlit", "run", "app.py", \
    "--server.port=8501", \
    "--server.address=0.0.0.0", \
    "--server.headless=true"]