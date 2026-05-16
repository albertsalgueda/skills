#!/usr/bin/env bash
# Krea MCP + skill trial battery
# Runs from /home/albert/.openclaw/workspace/krea-trial/runs/

set -euo pipefail
. "$HOME/.config/krea/env"
cd "$(dirname "$0")"

MCP="https://api.krea.ai/mcp"
HDR=( -H "Authorization: Bearer $KREA_API_KEY"
      -H "Content-Type: application/json"
      -H "Accept: application/json, text/event-stream"
      -H "MCP-Protocol-Version: 2025-11-25" )

call() {
  # $1 = label  $2 = json body  -> writes $1.json, prints elapsed + http
  local label="$1" body="$2" start end
  start=$(date +%s)
  curl -sS -X POST "$MCP" "${HDR[@]}" -d "$body" -o "${label}.json" -w "%{http_code}" > "${label}.http"
  end=$(date +%s)
  echo "$label http=$(cat ${label}.http) elapsed=$((end-start))s bytes=$(stat -c %s ${label}.json)"
}

tool() {
  # $1 = label  $2 = tool name  $3 = arguments json
  local label="$1" name="$2" args="$3"
  local body="{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"$name\",\"arguments\":$args}}"
  call "$label" "$body"
}

mkdir -p out
cd out

echo "## 1. catalog ##"
call cat_list  '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
tool cat_models     list_models       '{}'
tool schema_flux    get_model_schema  '{"model":"bfl/flux-1-dev"}'
tool schema_imagen4 get_model_schema  '{"model":"google/imagen-4"}'
tool schema_nano2   get_model_schema  '{"model":"google/nano-banana-2"}'
tool schema_topaz   get_model_schema  '{"model":"topaz/topaz"}'

echo "## 2. image archetypes ##"
tool img_fast     generate_image '{"model":"bfl/flux-1-dev","input":{"prompt":"a single red apple on a white background, studio light"},"sync":true,"timeoutSeconds":60}'
tool img_photo    generate_image '{"model":"google/imagen-4","input":{"prompt":"a photoreal interior of a scandinavian living room at golden hour, large floor-to-ceiling windows, oak floor, linen sofa"},"sync":true,"timeoutSeconds":120}'
tool img_nano2    generate_image '{"model":"google/nano-banana-2","input":{"prompt":"hero product shot of a transparent glass perfume bottle on a black marble plinth, soft top-down rim light, deep shadows"},"sync":true,"timeoutSeconds":120}'

echo "## 3. image-to-image / reference ##"
# Use the apple from img_fast as a style reference
APPLE_URL=$(jq -r '.result.content[0].text' img_fast.json | jq -r '.job.result.urls[0]' 2>/dev/null || true)
echo "apple_url=$APPLE_URL"
if [ -n "$APPLE_URL" ] && [ "$APPLE_URL" != "null" ]; then
  tool img_ref generate_image "{\"model\":\"bfl/flux-1-kontext-dev\",\"input\":{\"prompt\":\"the same apple, but make it green and add water droplets\",\"image\":\"$APPLE_URL\"},\"sync\":true,\"timeoutSeconds\":120}"
fi

echo "## 4. enhance ##"
if [ -n "$APPLE_URL" ] && [ "$APPLE_URL" != "null" ]; then
  tool enh_topaz enhance_image "{\"model\":\"topaz/topaz\",\"input\":{\"imageUrl\":\"$APPLE_URL\",\"upscaleFactor\":2},\"sync\":true,\"timeoutSeconds\":180}"
fi

echo "## 5. video async ##"
tool vid_submit generate_video '{"model":"bytedance/seedance-1-pro","input":{"prompt":"slow cinematic dolly across a coffee cup steaming on a wooden table at sunrise","duration":5},"sync":false}'
JOB_ID=$(jq -r '.result.content[0].text' vid_submit.json | jq -r '.job.job_id // .job.id // empty')
echo "video job_id=$JOB_ID"
if [ -n "$JOB_ID" ]; then
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 10
    tool vid_poll_$i get_job "{\"jobId\":\"$JOB_ID\"}"
    STATUS=$(jq -r '.result.content[0].text' vid_poll_$i.json | jq -r '.job.status // empty')
    echo "poll $i status=$STATUS"
    [ "$STATUS" = "completed" ] && break
    [ "$STATUS" = "failed" ] && break
  done
fi

echo "## 6. upload_asset ##"
# Tiny 1x1 png base64
TINY_PNG="iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII="
tool ua upload_asset "{\"filename\":\"tiny.png\",\"mimeType\":\"image/png\",\"fileData\":\"$TINY_PNG\"}"

echo "## DONE ##"
