#!/bin/bash
set -euo pipefail

# subset CRAM by removing uniquely mapped reads, then convert to FASTQ.
# keep multi-mapped (MAPQ == 0) and unmapped read; if either mate in a pair qualifies, both mates are kept.
# subsetted cram files are only saved in VM and will be deleted after session. only fastq files are written.

echo "$(date): Processing sample: ${SAMPLE_ID}"

# Use the data disk for temp files
mkdir -p /mnt/data/tmp

# Step 1: extract read names of multi-mapped (MAPQ==0) or unmapped reads
echo "Extracting multi-mapped/unmapped read names..."
samtools view --reference ${REF_FASTA} ${INPUT_CRAM} | \
  awk '($5 == 0) || (int($2) % 8 >= 4) {print $1}' | \
  sort -u > /mnt/data/tmp/${SAMPLE_ID}_subset_readnames.txt

echo "Found $(wc -l < /mnt/data/tmp/${SAMPLE_ID}_subset_readnames.txt) unique read names"

# Step 2: extract all reads matching those names (keeps both mates),
#          name-sort, and convert to paired FASTQ
# Using grep -F instead of samtools view -N (not available in older samtools)
echo "Extracting read pairs and converting to FASTQ..."
samtools view -h --reference ${REF_FASTA} ${INPUT_CRAM} | \
  awk 'BEGIN{while((getline line < "/mnt/data/tmp/'${SAMPLE_ID}'_subset_readnames.txt") > 0) names[line]=1} /^@/{print; next} ($1 in names){print}' | \
  samtools sort -n -@ 3 \
    -T /mnt/data/tmp/${SAMPLE_ID}_namesort | \
  samtools fastq -@ 3 \
    -1 ${OUTPUT_R1} \
    -2 ${OUTPUT_R2} \
    -0 /dev/null -s /dev/null

# Clean up temp files
rm -f /mnt/data/tmp/${SAMPLE_ID}_subset_readnames.txt

echo "$(date): Finished sample: ${SAMPLE_ID}"
