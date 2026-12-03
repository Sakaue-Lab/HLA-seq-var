#!/bin/bash
set -euo pipefail
# Filter a sample list down to samples that DON'T yet have a chr6 ALT region output in the bucket. re-submit only the missing samples

# Output file naming convention (from count_chr6_alt_host.bash):
#   ${BUCKET}/chr6_alt_region_depth/${SAMPLE_ID}_alt_region_depth.tsv
#
# Usage:
#   bash filter_chr6_alt_done_samples.bash [input_sample_list] [output_pending_list]
#

DEFAULT_INPUT="${HOME}/ra_pca_out/ra_herv_sample_list.txt"
INPUT_LIST="${1:-$DEFAULT_INPUT}"
DEFAULT_OUT="${INPUT_LIST%.*}_pending.txt"
OUTPUT_LIST="${2:-$DEFAULT_OUT}"

BUCKET="${USER_BUCKET:?Set USER_BUCKET to your GCS bucket (e.g. gs://your-bucket-name)}"
DEPTH_DIR="${BUCKET}/chr6_alt_region_depth"

if [[ ! -s "$INPUT_LIST" ]]; then
  echo "Missing or empty sample list: $INPUT_LIST" >&2
  exit 2
fi
if ! command -v gsutil >/dev/null 2>&1; then
  echo "gsutil not on PATH." >&2
  exit 3
fi

n_in=$(awk 'NF>0' "$INPUT_LIST" | wc -l | tr -d ' ')
echo "Input list:   $INPUT_LIST  ($n_in samples)"
echo "Bucket dir:   $DEPTH_DIR"
echo "Output list:  $OUTPUT_LIST"
echo

# List existing outputs in the bucket once 
DONE_IDS="$(mktemp)"
trap 'rm -f "$DONE_IDS"' EXIT


gsutil ls "${DEPTH_DIR}/*_alt_region_depth.tsv" 2>/dev/null \
  | awk -F/ '{print $NF}' \
  | sed 's/_alt_region_depth\.tsv$//' \
  | sort -u > "$DONE_IDS" || true

n_done=$(wc -l < "$DONE_IDS" | tr -d ' ')
echo "Existing outputs in bucket: $n_done"

# Diff: keep only IDs in INPUT_LIST that are NOT in DONE_IDS 
INPUT_SORTED="$(mktemp)"
trap 'rm -f "$DONE_IDS" "$INPUT_SORTED"' EXIT
awk 'NF>0' "$INPUT_LIST" | sort -u > "$INPUT_SORTED"

mkdir -p "$(dirname "$OUTPUT_LIST")"
comm -23 "$INPUT_SORTED" "$DONE_IDS" > "$OUTPUT_LIST"

n_pending=$(wc -l < "$OUTPUT_LIST" | tr -d ' ')
n_already=$(comm -12 "$INPUT_SORTED" "$DONE_IDS" | wc -l | tr -d ' ')
n_extra=$(comm -13 "$INPUT_SORTED" "$DONE_IDS"   | wc -l | tr -d ' ')

echo
echo "Samples already done (in list AND bucket):  $n_already"
echo "Samples pending      (in list, not bucket): $n_pending  -> $OUTPUT_LIST"
echo "Bucket-only outputs  (not in current list): $n_extra"
echo
echo "Next step:"
echo "  bash count_chr6_alt_host.bash $OUTPUT_LIST 8"
