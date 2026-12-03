#!/bin/bash
set -euo pipefail

# Worker: count mapped reads in random regions from a CRAM file
# Inputs (via dsub): INPUT_CRAM, REF_FASTA, RANDOM_REGIONS
# Output (via dsub): OUTPUT_COUNTS
# Env (via dsub): SAMPLE_ID

echo "$(date): Processing sample: ${SAMPLE_ID}"

# count mapped reads per random region
while read chr start end rest; do
  count=$(samtools view -c -F 4 -T ${REF_FASTA} ${INPUT_CRAM} "${chr}:${start}-${end}")
  echo -e "${chr}\t${start}\t${end}\t${count}\t${SAMPLE_ID}"
done < ${RANDOM_REGIONS} > ${OUTPUT_COUNTS}

echo "$(date): Finished sample: ${SAMPLE_ID}"
