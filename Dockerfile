FROM ghcr.io/ggml-org/llama.cpp:server-cuda12-b13235
RUN apt-get update && apt-get install -y --no-install-recommends python3-pip mawk && pip install --break-system-packages huggingface_hub==2.7.0 && rm -rf /var/lib/apt/lists/*
COPY log.awk /log.awk
COPY start.sh /start.sh
RUN chmod +x /start.sh
ARG MODEL=qwen4
COPY models/${MODEL}.env /model.env
ENTRYPOINT ["/start.sh"]
