#!/bin/bash
set -euo pipefail

# Create sample_list.txt with 1 sample each from AFR, AMR, EAS ancestry
# Usage: bash create_sample_list_by_ancestry.bash

ANCESTRY_FILE="$CDR_STORAGE_PATH/wgs/short_read/snpindel/aux/ancestry/echo_v4_r2.ancestry_preds.tsv"

gsutil -u "$GOOGLE_PROJECT" cat "$ANCESTRY_FILE" \
  | awk -F'\t' '$2 == "afr" || $2 == "amr" || $2 == "eas" { print $1, $2 }' \
  | sort -k2,2 -u \
  | cut -d' ' -f1 > sample_list.txt

echo "sample_list.txt:"
cat sample_list.txt
