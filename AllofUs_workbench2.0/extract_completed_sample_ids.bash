#!/bin/bash
set -euo pipefail

# Compare a sample list against completed files in GCS
# Usage: bash extract_completed_sample_ids.bash <sample_list.txt>

INPUT_LIST="${1:?Usage: bash extract_completed_sample_ids.bash <sample_list.txt>}"

if [[ ! -f "${INPUT_LIST}" ]]; then
  echo "ERROR: ${INPUT_LIST} not found"
  exit 1
fi

BUCKET="gs://cloned-hg38-custom-ref-wb-cordial-walnut-9234"
FASTQ_DIR="${BUCKET}/fastq_subset"
BAM_DIR="${BUCKET}/bam_subset"
COUNTS_DIR="${BUCKET}/normalize_depth"

TOTAL=$(wc -l < "${INPUT_LIST}")
echo "=== Comparing ${INPUT_LIST} (${TOTAL} samples) against GCS ==="

# Get completed FASTQ IDs (paired R1+R2)
gsutil ls "${FASTQ_DIR}/*_R1.fastq.gz" 2>/dev/null \
  | sed 's|.*/||; s/_R1\.fastq\.gz$//' | sort > /tmp/fastq_r1.txt || true
gsutil ls "${FASTQ_DIR}/*_R2.fastq.gz" 2>/dev/null \
  | sed 's|.*/||; s/_R2\.fastq\.gz$//' | sort > /tmp/fastq_r2.txt || true
comm -12 /tmp/fastq_r1.txt /tmp/fastq_r2.txt > /tmp/fastq_paired.txt

# Get completed BAM IDs
gsutil ls "${BAM_DIR}/*_bwa_pair_1004.bam" 2>/dev/null \
  | sed 's|.*/||; s/_bwa_pair_1004\.bam$//' | sort > /tmp/bam.txt || true

# Get completed custom read count IDs
gsutil ls "${COUNTS_DIR}/*_custom_reads_subset.txt" 2>/dev/null \
  | sed 's|.*/||; s/_custom_reads_subset\.txt$//' | sort > /tmp/custom.txt || true

# With FASTQ
comm -12 <(sort "${INPUT_LIST}") /tmp/fastq_paired.txt > with_fastq.txt || true
echo "  With FASTQ: $(wc -l < with_fastq.txt)"
echo "  -> with_fastq.txt"

# With BAM
comm -12 <(sort "${INPUT_LIST}") /tmp/bam.txt > with_bam.txt || true
echo "  With BAM: $(wc -l < with_bam.txt)"
echo "  -> with_bam.txt"

# With custom reads
comm -12 <(sort "${INPUT_LIST}") /tmp/custom.txt > with_custom_reads.txt || true
echo "  With custom reads: $(wc -l < with_custom_reads.txt)"
echo "  -> with_custom_reads.txt"

echo ""
echo "=== Missing ==="
