#!/bin/bash
set -uo pipefail

# extract N sample IDs from the manifest.csv for cram files and write to sample_list.txt
# usage: bash create_sample_list.bash <number_of_samples>

N=${1:-}

if [[ -z "${N}" ]]; then
  echo "Usage: bash create_sample_list.bash <number_of_samples>"
  echo "Example: bash create_sample_list.bash 15"
  exit 1
fi

# columns are sample_id, cram_path, crai_path
MANIFEST="/home/rstudio/workspace/data_controlledtier/vwb-aou-datasets-controlled/v8/wgs/cram/manifest.csv"
OUTPUT="sample_list.txt"

# available samples (skip header)
TOTAL=$(tail -n +2 "${MANIFEST}" | wc -l | tr -d ' ')

if [[ ${N} -gt ${TOTAL} ]]; then
  echo "WARNING: Requested ${N} samples but manifest only has ${TOTAL}. Using all ${TOTAL}."
  N=${TOTAL}
fi

# Extract first N sample IDs (skip header, take column 1)
awk -F',' -v n="${N}" 'NR > 1 && NR <= n+1 { print $1 }' "${MANIFEST}" > "${OUTPUT}"

echo "Wrote ${N} sample IDs to ${OUTPUT}:"
cat "${OUTPUT}"
echo ""
echo "Total samples available in manifest: ${TOTAL}"
