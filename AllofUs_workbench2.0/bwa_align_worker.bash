#!/bin/bash
set -euo pipefail

# script for BWA-MEM2 alignment

echo "$(date): Processing sample: ${SAMPLE_ID}"
echo "R1: ${INPUT_R1}"
echo "R2: ${INPUT_R2}"
echo "Reference: ${REF_FASTA}"

# Use the data disk for temp files
mkdir -p /mnt/data/tmp

# Paired-end BWA-MEM2 alignment, pipe to samtools sort
bwa-mem2 mem -t 16 ${REF_FASTA} \
  ${INPUT_R1} \
  ${INPUT_R2} | \
  samtools sort -@ 8 \
  -T /mnt/data/tmp/${SAMPLE_ID}_bwa_sort \
  -o ${OUTPUT_BAM}

# Index the BAM file
samtools index ${OUTPUT_BAM}

# Get idxstats for custom_chr
echo "=== idxstats for custom_chr ==="
samtools idxstats ${OUTPUT_BAM} | grep custom_chr

echo "$(date): Finished sample: ${SAMPLE_ID}"