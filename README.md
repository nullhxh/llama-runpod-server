# llama-runpod-server

Minimal llama.cpp CUDA image that pulls a Hugging Face GGUF at startup; built for disposable RunPod pods.

## Tags

Each tag has the settings for one model built in, from `models/<tag>.env`. The model itself is downloaded at startup.

| Tag | Model | GPU |
|---|---|---|
| `qwen4` | Huihui Qwen4-35B-A3B abliterated, UD-Q5_K_XL, vision | 48 GB |

To add a model, create `models/<tag>.env` and add `<tag>` to the matrix in `.github/workflows/build.yml`. There is no `latest` tag. After a successful build on `main`, older images are deleted, with their commit tags.

## RunPod template

- Image: `ghcr.io/nullhxh/llama-runpod-server:qwen4`
- GPU: A40 or RTX A6000 (48 GB)
- CUDA version filter: 12.8 and everything newer
- Container disk: 60 GB
- Volume disk: 0
- HTTP port: 8080

The image contains CUDA 12.8.1 and needs a host driver that supports CUDA 12.8 or newer, including 13.x. Keep the `server-cuda12` base: `server-cuda13` requires CUDA 13.5 or newer.

### Environment variables

```
LLAMA_API_KEY={{ RUNPOD_SECRET_LLAMA_KEY }}
HF_TOKEN={{ RUNPOD_SECRET_HF_TOKEN }}
```

Any variable from `models/<tag>.env` can be overridden in the template. When changing `MODEL_REPO`, also set `MODEL_DIR` and the `MMPROJ_*` variables to match; set `MMPROJ_REPO` to an empty value for text-only models. `MODEL_FILE` is optional; without it the first `.gguf` in `MODEL_DIR` is loaded and the other shards follow.

`LLAMA_API_KEY` is required; the container exits at startup without it. Fast Hugging Face downloads are on by default through `HF_XET_HIGH_PERFORMANCE=1`; set it to `0` if a pod runs short on CPU or memory while downloading.

`HF_TOKEN` is optional for public models and required for private or gated ones; a read token is enough.

### Start command

Leave it empty to use the built-in `START_ARGS`, which is the split context command below. A start command set in the template replaces `START_ARGS` completely.

Shared context: one request can use up to the full 768K, and both slots draw from the same pool.

```
-c 786432 -np 2 --kv-unified -fa on -ctk q8_0 -ctv q8_0 --spec-draft-type-k q8_0 --spec-draft-type-v q8_0 -ot per_layer_token_embd=CPU --spec-type draft-mtp --spec-draft-n-max 2 --fit off --n-gpu-layers all --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 --alias qwen4 --host 0.0.0.0 --port 8080
```

Split context: each of the two slots gets a fixed 384K (393216 tokens).

```
-c 786432 -np 2 -fa on -ctk q8_0 -ctv q8_0 --spec-draft-type-k q8_0 --spec-draft-type-v q8_0 -ot per_layer_token_embd=CPU --spec-type draft-mtp --spec-draft-n-max 2 --fit off --n-gpu-layers all --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 --alias qwen4 --host 0.0.0.0 --port 8080
```

For speed, prefer split context: the slots do not share a cache, so a long chat in one should not slow down the other. With a single request and an empty second slot, both should run at about the same speed. Use shared context only when one chat needs more than 384K. This follows from how llama.cpp handles the cache and has not been benchmarked; compare `predicted_per_second` and `prompt_per_second` in the `timings` field of a response to measure it.

Both use q8_0 KV for both the main and the MTP draft cache, vision projector loaded from `MMPROJ_REPO`. Fits a 48 GB A40 with UD-Q5_K_XL.

If the load runs out of VRAM, lower `-c` to `524288`. For the full `1048576` context, drop `--spec-type`, `--spec-draft-n-max` and the `--spec-draft-type-*` flags.

Without `--host` and `--port` in the start command the server listens on `0.0.0.0:8080`.

## License

MIT, see [LICENSE](LICENSE). Models are downloaded at startup and keep their own licenses.
