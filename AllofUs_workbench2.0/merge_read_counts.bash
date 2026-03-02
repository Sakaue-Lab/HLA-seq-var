#!/bin/bash
set -euo pipefail

# merge per-sample normalize-depth results after all dsub jobs complete (local)
# custom_chr counts: extracted from bwa_align logs 
# random region counts: from dsub normalize_depth jobs
#
# outputs (tab-delimited .txt with column headers):
#   custom_mapped_reads.txt  - sample, mapped_reads
#   all_random_counts.txt    - chr, start, end, count, sample

RESULTS_DIR="gs://hg38-custom-ref-wb-halcyon-onion-351/normalize_depth"
LOG_DIR="gs://hg38-custom-ref-wb-halcyon-onion-351/logs/bwa_align"
WORK_DIR="/home/rstudio/herv_seq/normalize_depth"
SAMPLE_LIST="sample_list_v1.txt"

mkdir -p "${WORK_DIR}"

# Initialize output files with tab-delimited headers
echo -e "sample\tmapped_reads" > "${WORK_DIR}/custom_mapped_reads.txt"
echo -e "chr\tstart\tend\tcount\tsample" > "${WORK_DIR}/all_random_counts.txt"

MISSING=0
MERGED=0

while read -r SAMPLE_ID; do
  [[ -z "${SAMPLE_ID}" ]] && continue

  RANDOM_FILE="${RESULTS_DIR}/${SAMPLE_ID}_random_counts.txt"

  # Check if random counts exist
  if ! gsutil -q stat "${RANDOM_FILE}" 2>/dev/null; then
    echo "WARNING: Missing random counts for ${SAMPLE_ID}, skipping."
    MISSING=$((MISSING + 1))
    continue
  fi

  # Get custom_chr count from bwa_align stdout log
  STDOUT_LOG=$(gsutil ls ${LOG_DIR}/${SAMPLE_ID}/*-stdout.log 2>/dev/null | tail -1)
  if [[ -n "${STDOUT_LOG}" ]]; then
    count=$(gsutil cat "${STDOUT_LOG}" 2>/dev/null | grep "^custom_chr" | awk '{print $3}')
    if [[ -n "${count}" ]]; then
      echo -e "${SAMPLE_ID}\t${count}" >> "${WORK_DIR}/custom_mapped_reads.txt"
    else
      echo "WARNING: No custom_chr idxstats in log for ${SAMPLE_ID}"
      echo -e "${SAMPLE_ID}\tNA" >> "${WORK_DIR}/custom_mapped_reads.txt"
    fi
  else
    echo "WARNING: No bwa_align log found for ${SAMPLE_ID}"
    echo -e "${SAMPLE_ID}\tNA" >> "${WORK_DIR}/custom_mapped_reads.txt"
  fi

  # Append random counts
  gsutil cat "${RANDOM_FILE}" >> "${WORK_DIR}/all_random_counts.txt"
  MERGED=$((MERGED + 1))
  echo "  Merged: ${SAMPLE_ID}"
done < "${SAMPLE_LIST}"

echo ""
echo "Merged ${MERGED} samples (${MISSING} missing)"
echo ""
echo "Output files:"
echo "  ${WORK_DIR}/custom_mapped_reads.txt"
echo "  ${WORK_DIR}/all_random_counts.txt"
echo ""

# Preview
echo "=== custom_mapped_reads.csv ==="
cat "${WORK_DIR}/custom_mapped_reads.txt"
echo ""
echo "=== all_random_counts.txt (first 10 lines) ==="
head -10 "${WORK_DIR}/all_random_counts.txt"
echo ""

# Upload merged results to bucket
gsutil cp "${WORK_DIR}/custom_mapped_reads.txt" "${RESULTS_DIR}/custom_mapped_reads.txt"
gsutil cp "${WORK_DIR}/all_random_counts.txt" "${RESULTS_DIR}/all_random_counts.txt"

echo "Uploaded merged results to ${RESULTS_DIR}/"
