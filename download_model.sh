#!/usr/bin/env bash
set -euo pipefail

REPO="${HF_REPO:-unsloth/Qwen3.6-27B-GGUF}"
FILE="${HF_FILE:-Qwen3.6-27B-Q4_K_M.gguf}"
OUT="/models/${FILE}"

if [ -f "$OUT" ]; then
    size=$(du -sh "$OUT" | cut -f1)
    echo "Already exists (${size}): ${OUT}"
    exit 0
fi

echo "Downloading ${REPO}/${FILE} -> /models/"
pip install -q --root-user-action=ignore huggingface_hub
hf download "$REPO" "$FILE" --local-dir /models
echo "Done: ${OUT}"
