#!/bin/bash
set -euo pipefail

# Create sample_list.txt with N samples each from AFR, AMR, EAS ancestry
# Usage:
#   bash 01_create_sample_list_by_ancestry.bash              # default: 1 per group (3 total)
#   bash 01_create_sample_list_by_ancestry.bash 35           # 35 per group (105 total)
#   bash 01_create_sample_list_by_ancestry.bash 35 exclude.txt  # 35 per group, excluding samples in file

N_PER_ANCESTRY="${1:-1}"
EXCLUDE_FILE="${2:-}"
ANCESTRY_FILE="$CDR_STORAGE_PATH/wgs/short_read/snpindel/aux/ancestry/echo_v4_r2.ancestry_preds.tsv"

if [[ -n "${EXCLUDE_FILE}" ]]; then
  echo "Excluding $(wc -l < "${EXCLUDE_FILE}") samples from ${EXCLUDE_FILE}"
fi

gsutil -u "$GOOGLE_PROJECT" cat "$ANCESTRY_FILE" \
  | awk -F'\t' -v n="${N_PER_ANCESTRY}" -v efile="${EXCLUDE_FILE}" '
      BEGIN {
        if (efile != "") {
          while ((getline line < efile) > 0) {
            exclude[line] = 1
          }
        }
      }
      ($2 == "afr" || $2 == "amr" || $2 == "eas") && !($1 in exclude) && count[$2] < n {
        print $1; count[$2]++
      }' \
  > sample_list.txt

echo "Created sample_list.txt ($(wc -l < sample_list.txt) samples, ${N_PER_ANCESTRY} per ancestry)"
