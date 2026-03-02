#!/bin/bash
set -euo pipefail

# runs local
# - conda install -c bioconda bwa-mem2 -y
# - samtools (pre-installed on workbench)
# - file: ./consensus_majority.fa

HG38_SOURCE="gs://gcp-public-data--broad-references/hg38/v0/Homo_sapiens_assembly38.fasta"
CONSENSUS_FA="/home/rstudio/herv_seq/hg38-custom/consensus_majority.fa"
WORK_DIR="/home/rstudio/herv_seq/hg38-custom"
CUSTOM_REF_BUCKET="gs://hg38-custom-ref-wb-halcyon-onion-351/hg38-custom"

# Tool paths (conda bin not always on PATH in bash scripts)
BWA_MEM2="/opt/conda/bin/bwa-mem2"
SAMTOOLS=$(which samtools 2>/dev/null || echo "/opt/workbench-tools/1/bin/samtools")

# ----- Copy hg38 reference from Broad public bucket -----

echo "=== Copying hg38 reference from Broad public bucket ==="
if [[ -f "hg38.fa" ]]; then
  echo "hg38.fa already exists locally. Skipping download."
else
  gsutil cp "${HG38_SOURCE}" hg38.fa
  echo "Download complete."
fi

# ----- Append custom consensus sequence -----

echo "=== Creating hg38_custom.fa with custom contig ==="
cp hg38.fa hg38_custom.fa
echo ">custom_chr" >> hg38_custom.fa
grep -v "^>" "${CONSENSUS_FA}" >> hg38_custom.fa

# Check that custom_chr exists
${SAMTOOLS} faidx hg38_custom.fa
echo "=== Verifying custom_chr in index ==="
grep custom_chr hg38_custom.fa.fai

# ----- Index for bwa-mem2 -----

echo "=== Indexing hg38_custom.fa with bwa-mem2 ==="
${BWA_MEM2} index hg38_custom.fa

# ----- Upload to workspace bucket -----

echo "=== Uploading custom reference to workspace bucket ==="
gsutil -m cp hg38_custom.fa* "${CUSTOM_REF_BUCKET}/"

echo "Custom reference files uploaded to: ${CUSTOM_REF_BUCKET}/"
echo "Files:"
gsutil ls "${CUSTOM_REF_BUCKET}/"
