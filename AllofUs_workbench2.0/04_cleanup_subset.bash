#!/bin/bash
set -euo pipefail

BUCKET="gs://cloned-hg38-custom-ref-wb-cordial-walnut-9234"
FASTQ_DIR="${BUCKET}/fastq_subset"
BAM_DIR="${BUCKET}/bam_subset"
SAMPLE_LIST="${1:-sample_list.txt}"

echo ""
echo "Deleting subset FASTQs..."
while read -r SAMPLE_ID; do
  [[ -z "${SAMPLE_ID}" ]] && continue
  gsutil -q rm "${FASTQ_DIR}/${SAMPLE_ID}_R1.fastq.gz" 2>/dev/null && echo "  Deleted ${SAMPLE_ID} R1" || echo "  ${SAMPLE_ID} R1 not found"
  gsutil -q rm "${FASTQ_DIR}/${SAMPLE_ID}_R2.fastq.gz" 2>/dev/null && echo "  Deleted ${SAMPLE_ID} R2" || echo "  ${SAMPLE_ID} R2 not found"
done < "${SAMPLE_LIST}"

echo ""
echo "Deleting subset BAMs..."
while read -r SAMPLE_ID; do
  [[ -z "${SAMPLE_ID}" ]] && continue
  gsutil -q rm "${BAM_DIR}/${SAMPLE_ID}_bwa_pair_1004.bam" 2>/dev/null && echo "  Deleted ${SAMPLE_ID} BAM" || echo "  ${SAMPLE_ID} BAM not found"
  gsutil -q rm "${BAM_DIR}/${SAMPLE_ID}_bwa_pair_1004.bam.bai" 2>/dev/null && echo "  Deleted ${SAMPLE_ID} BAI" || echo "  ${SAMPLE_ID} BAI not found"
done < "${SAMPLE_LIST}"

echo ""
echo "Cleanup complete."
