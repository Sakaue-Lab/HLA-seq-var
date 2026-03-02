#!/bin/bash
set -euo pipefail

# Worker script for CRAM-to-FASTQ conversion (unchanged from old workbench)

echo "$(date): Processing sample: ${SAMPLE_ID}"

# Use the data disk for temp files (more space than /tmp)
mkdir -p /mnt/data/tmp

# Sort CRAM by name and convert to FASTQ
# -@ 12 for sort (CPU-heavy), -@ 4 for fastq (mostly I/O)
samtools sort -n -@ 12 \
  -T /mnt/data/tmp/${SAMPLE_ID}_namesort \
  --reference ${REF_FASTA} \
  ${INPUT_CRAM} | \
  samtools fastq -@ 4 \
  -1 ${OUTPUT_R1} \
  -2 ${OUTPUT_R2} \
  -0 /dev/null -s /dev/null -

echo "$(date): Finished sample: ${SAMPLE_ID}"
