#!/usr/bin/env bash
# Throwaway HLS fixtures for spike 9.1 (design Decision 8).
# Requires: ffmpeg (brew install ffmpeg). Generated output is git-ignored.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${SCRIPT_DIR}/fixtures"
SMOKE_ONLY=0

usage() {
  echo "Usage: $0 [--smoke-only]"
  echo "  --smoke-only  Generate only the smoke fixture (10 s, one TS rendition)."
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --smoke-only) SMOKE_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

if ! command -v ffmpeg >/dev/null 2>&1; then
  echo "ffmpeg is required. Install with: brew install ffmpeg" >&2
  exit 1
fi

mkdir -p "${OUT_DIR}"

generate_smoke() {
  local dir="${OUT_DIR}/smoke-ts"
  rm -rf "${dir}"
  mkdir -p "${dir}"
  echo "Generating smoke fixture in ${dir} …"
  ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "testsrc=duration=10:size=640x360:rate=30" \
    -f lavfi -i "sine=frequency=440:duration=10" \
    -c:v libx264 -pix_fmt yuv420p -profile:v main -level 3.1 \
    -c:a aac -b:a 128k \
    -f hls -hls_time 4 -hls_list_size 0 -hls_segment_type mpegts \
    -hls_flags independent_segments \
    "${dir}/index.m3u8"
}

# 60 s VOD ladder: 360p / 720p / 1080p (MPEG-TS segments).
generate_ts_ladder() {
  local name="$1"
  local dir="${OUT_DIR}/${name}"
  rm -rf "${dir}"
  mkdir -p "${dir}"
  echo "Generating TS ladder ${name} …"
  local vf360="scale=640:360"
  local vf720="scale=1280:720"
  local vf1080="scale=1920:1080"
  ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "testsrc=duration=60:size=1920x1080:rate=30" \
    -f lavfi -i "sine=frequency=440:duration=60" \
    -filter_complex \
    "[0:v]split=3[v360][v720][v1080];[v360]${vf360}[out360];[v720]${vf720}[out720];[v1080]${vf1080}[out1080]" \
    -map "[out360]" -map 1:a -c:v:0 libx264 -pix_fmt yuv420p -b:v:0 800k -c:a:0 aac -b:a:0 128k \
    -map "[out720]" -map 1:a -c:v:1 libx264 -pix_fmt yuv420p -b:v:1 2500k -c:a:1 aac -b:a:1 128k \
    -map "[out1080]" -map 1:a -c:v:2 libx264 -pix_fmt yuv420p -b:v:2 5000k -c:a:2 aac -b:a:2 128k \
    -var_stream_map "v:0,a:0 v:1,a:1 v:2,a:2" \
    -master_pl_name master.m3u8 \
    -f hls -hls_time 4 -hls_list_size 0 -hls_segment_type mpegts \
    -hls_flags independent_segments \
    "${dir}/stream_%v.m3u8"
}

# fMP4 packaging of the same ladder.
generate_fmp4_ladder() {
  local name="$1"
  local dir="${OUT_DIR}/${name}"
  rm -rf "${dir}"
  mkdir -p "${dir}"
  echo "Generating fMP4 ladder ${name} …"
  ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "testsrc=duration=60:size=1920x1080:rate=30" \
    -f lavfi -i "sine=frequency=440:duration=60" \
    -filter_complex \
    "[0:v]split=3[v360][v720][v1080];[v360]scale=640:360[out360];[v720]scale=1280:720[out720];[v1080]scale=1920:1080[out1080]" \
    -map "[out360]" -map 1:a -c:v:0 libx264 -pix_fmt yuv420p -b:v:0 800k -c:a:0 aac -b:a:0 128k \
    -map "[out720]" -map 1:a -c:v:1 libx264 -pix_fmt yuv420p -b:v:1 2500k -c:a:1 aac -b:a:1 128k \
    -map "[out1080]" -map 1:a -c:v:2 libx264 -pix_fmt yuv420p -b:v:2 5000k -c:a:2 aac -b:a:2 128k \
    -var_stream_map "v:0,a:0 v:1,a:1 v:2,a:2" \
    -master_pl_name master.m3u8 \
    -f hls -hls_time 4 -hls_list_size 0 -hls_segment_type fmp4 \
    -hls_flags independent_segments \
    "${dir}/stream_%v.m3u8"
}

generate_aes128_copy() {
  local src="${OUT_DIR}/vod-ts"
  local dir="${OUT_DIR}/vod-ts-aes128"
  if [[ ! -f "${src}/master.m3u8" ]]; then
    echo "Missing ${src}/master.m3u8; generate vod-ts first." >&2
    exit 1
  fi
  rm -rf "${dir}"
  mkdir -p "${dir}"
  local keyfile="${dir}/enc.key"
  local keyinfo="${dir}/keyinfo.txt"
  openssl rand 16 > "${keyfile}"
  local url_path="enc.key"
  printf '%s\n%s\n%s\n' "${url_path}" "${keyfile}" "$(openssl rand -hex 16)" > "${keyinfo}"
  echo "Generating AES-128 copy in ${dir} …"
  ffmpeg -hide_banner -loglevel error -y \
    -i "${src}/master.m3u8" -c copy \
    -hls_key_info_file "${keyinfo}" \
    -f hls -hls_time 4 -hls_list_size 0 -hls_segment_type mpegts \
    "${dir}/index.m3u8"
  cp "${keyfile}" "${dir}/"
}

# Separate audio rendition (#EXT-X-MEDIA:TYPE=AUDIO).
generate_separate_audio() {
  local dir="${OUT_DIR}/vod-separate-audio"
  rm -rf "${dir}"
  mkdir -p "${dir}/audio" "${dir}/video"
  echo "Generating separate-audio fixture in ${dir} …"
  ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "testsrc=duration=60:size=1280x720:rate=30" \
    -f lavfi -i "sine=frequency=440:duration=60" \
    -c:v libx264 -pix_fmt yuv420p -b:v 2500k -an \
    -f hls -hls_time 4 -hls_list_size 0 -hls_segment_type mpegts \
    "${dir}/video/video.m3u8"
  ffmpeg -hide_banner -loglevel error -y \
    -f lavfi -i "sine=frequency=880:duration=60" \
    -c:a aac -b:a 128k \
    -f hls -hls_time 4 -hls_list_size 0 -hls_segment_type mpegts \
    "${dir}/audio/audio.m3u8"
  cat > "${dir}/master.m3u8" <<EOF
#EXTM3U
#EXT-X-VERSION:6
#EXT-X-INDEPENDENT-SEGMENTS
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="Main",DEFAULT=YES,URI="audio/audio.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=2800000,RESOLUTION=1280x720,CODECS="avc1.4d401f,mp4a.40.2",AUDIO="audio"
video/video.m3u8
EOF
}

generate_smoke

if [[ "${SMOKE_ONLY}" -eq 1 ]]; then
  echo "Smoke fixture ready under ${OUT_DIR}/smoke-ts"
  exit 0
fi

generate_ts_ladder "vod-ts"
generate_fmp4_ladder "vod-fmp4"
generate_aes128_copy
generate_separate_audio

echo "All fixtures written under ${OUT_DIR}"