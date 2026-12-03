#!/bin/bash
set -euo pipefail

# Remove chr6_GL000256v2_alt and chr6_GL000252v2_alt from hg38_custom.fa
# Then build BWA-MEM2 index for the new reference

echo "$(date): Removing chr6 ALT contigs from reference"

mkdir -p /mnt/data/tmp

# Step 1: List all contigs, exclude the two ALT contigs
# Extract just the contig name (first field after '>'), not the full header
awk '/^>/ {print $1}' ${INPUT_FA} | sed 's/>//' | \
  grep -v "chr6_GL000256v2_alt" | \
  grep -v "chr6_GL000252v2_alt" \
  > /mnt/data/tmp/keep_contigs.txt

TOTAL=$(grep -c "^>" ${INPUT_FA})
KEEP=$(wc -l < /mnt/data/tmp/keep_contigs.txt)
echo "  Total contigs: ${TOTAL}"
echo "  Keeping: ${KEEP} (removing 2 chr6 ALT contigs)"

# Step 2: Extract kept contigs using -r flag (reads regions from file)
echo "Extracting contigs..."
samtools faidx ${INPUT_FA} -r /mnt/data/tmp/keep_contigs.txt > ${OUTPUT_FA}

# Step 3: Index the new FASTA
echo "Indexing FASTA..."
samtools faidx ${OUTPUT_FA}
# .fai is written next to OUTPUT_FA, which dsub delocalizes as OUTPUT_FAI

# Step 4: Build BWA-MEM2 index
echo "Building BWA-MEM2 index (this takes a while)..."
bwa-mem2 index ${OUTPUT_FA}
# Index files (.0123, .amb, .ann, .bwt.2bit.64, .pac) are written next to OUTPUT_FA
# dsub delocalizes them via the --output flags

# Verify
echo ""
echo "=== Verification ==="
echo "New FASTA contigs: $(grep -c "^>" ${OUTPUT_FA})"
echo "Confirming excluded contigs are gone:"
grep "chr6_GL000256v2_alt\|chr6_GL000252v2_alt" ${OUTPUT_FA}.fai && echo "ERROR: ALT contigs still present!" || echo "  Confirmed: both ALT contigs removed"

echo ""
echo "$(date): Done."
