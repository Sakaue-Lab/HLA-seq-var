#!/bin/bash
set -euo pipefail

# Worker script: BWA-MEM2 alignment to custom reference (no chr6 ALT contigs)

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

# Extract custom_chr mapped read count to output file
mapped=$(samtools view -c -F 4 ${OUTPUT_BAM} custom_chr)
echo -e "${SAMPLE_ID}\t${mapped}" > ${OUTPUT_CUSTOM}
echo "  custom_chr mapped reads: ${mapped}"

echo "$(date): Finished sample: ${SAMPLE_ID}"
