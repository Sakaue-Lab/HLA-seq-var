#!/bin/bash
set -euo pipefail

# Delete intermediate FASTQ and BAM files for completed samples
# Usage: bash 04_cleanup.bash [sample_list.txt]

BUCKET="${USER_BUCKET:?Set USER_BUCKET to your GCS bucket (e.g. gs://your-bucket-name)}"
INPUT_FILE="${1:-sample_list.txt}"

echo "Cleaning up FASTQ and BAM files for samples in: ${INPUT_FILE}"

while read -r SAMPLE_ID; do
  [[ -z "${SAMPLE_ID}" ]] && continue
  echo "Deleting: ${SAMPLE_ID}"
  gsutil -m rm -f \
    "${BUCKET}/fastq_no_chr6alt/${SAMPLE_ID}_R1.fastq.gz" \
    "${BUCKET}/fastq_no_chr6alt/${SAMPLE_ID}_R2.fastq.gz" \
    "${BUCKET}/bam_no_chr6alt/${SAMPLE_ID}_bwa_pair_1004.bam" \
    "${BUCKET}/bam_no_chr6alt/${SAMPLE_ID}_bwa_pair_1004.bam.bai" \
    2>/dev/null || true
done < "${INPUT_FILE}"

echo "Done."
