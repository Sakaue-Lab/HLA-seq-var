#!/bin/bash
set -euo pipefail

# one-time step: generate random 1004bp regions across 22 autosomes
# input:  hg38_custom.fa.fai
# output: random_regions.bed
# local job; upload random_regions to bucket
#

BUCKET="${USER_BUCKET:?Set USER_BUCKET to your GCS bucket (e.g. gs://your-bucket-name)}"
REF_FAI="${BUCKET}/hg38-custom/hg38_custom.fa.fai"
OUTPUT_BUCKET="${BUCKET}/normalize_depth"
REGION_LENGTH=1004
REGIONS_PER_CHROM=10

WORK_DIR="/home/rstudio/herv_seq/normalize_depth"
mkdir -p "${WORK_DIR}"

echo "Downloading reference index..."
gsutil cp "${REF_FAI}" "${WORK_DIR}/hg38_custom.fa.fai"

# Extract autosome sizes (chr1-chr22)
awk '$1 ~ /^chr[0-9]+$/ {print $1"\t"$2}' "${WORK_DIR}/hg38_custom.fa.fai" > "${WORK_DIR}/chrom.sizes"

echo "Generating ${REGIONS_PER_CHROM} random ${REGION_LENGTH}bp regions per autosome..."

# Generate random regions using python 
python3 -c "
import random
random.seed(42)  # reproducible

region_len = ${REGION_LENGTH}
n_regions = ${REGIONS_PER_CHROM}

with open('${WORK_DIR}/chrom.sizes') as f:
    chroms = [(line.split()[0], int(line.split()[1])) for line in f]

regions = []
for chrom, size in chroms:
    for _ in range(n_regions):
        start = random.randint(0, size - region_len)
        end = start + region_len
        regions.append((chrom, start, end))

# Sort by chrom, start
regions.sort(key=lambda x: (int(x[0].replace('chr','')) if x[0].replace('chr','').isdigit() else 99, x[1]))

with open('${WORK_DIR}/random_regions.bed', 'w') as f:
    for chrom, start, end in regions:
        f.write(f'{chrom}\t{start}\t{end}\n')
"

# upload to bucket
gsutil cp "${WORK_DIR}/random_regions.bed" "${OUTPUT_BUCKET}/random_regions.bed"
echo ""
echo "Total regions: $(wc -l < "${WORK_DIR}/random_regions.bed")"