#!/bin/bash
set -euo pipefail

# Generate HPRC sample list from release-2 assembly filenames.
# Handles both naming schemes:
#   trio-phased      {SAMPLE}_{mat|pat}_hprc_r2_*.fa.gz
#   non-trio phased  {SAMPLE}_{hap1|hap2}_hprc_r2_*.fa.gz
OUTDIR=/mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast
mkdir -p ${OUTDIR}

ls /mmfs1/gscratch/stergachislab/HPRC/assemblies/*_hprc_r2_*.fa.gz \
  | sed -E 's|.*/||; s/_(mat|pat|hap1|hap2)_hprc_r2_.*//' | sort -u \
  > ${OUTDIR}/hprc_sample_list.txt

echo "Sample list written to: ${OUTDIR}/hprc_sample_list.txt"
echo "Total samples: $(wc -l < ${OUTDIR}/hprc_sample_list.txt)"
echo "Set --array=1-$(wc -l < ${OUTDIR}/hprc_sample_list.txt) in blast_assemblies.q"

# 2026-09-11: 230 samples (126 mat/pat + 104 hap1/hap2)
