#!/bin/bash
set -euo pipefail

# Merge per-sample BLAST results after all array jobs complete.
# presence_absence.txt is LONG format: one row per haplotype
#   sample  haplotype(mat|pat|hap1|hap2)  status(present|absent)
OUTDIR=/mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast

echo -e "sample\thaplotype\tstatus" > ${OUTDIR}/presence_absence.txt
cat ${OUTDIR}/results/*_presence_absence.txt >> ${OUTDIR}/presence_absence.txt

echo -e "sample\thaplotype\tscaffold\tpident\tlength\tqstart\tqend\tsstart\tsend\tevalue\tstrand" > ${OUTDIR}/blast_results.txt
tail -n +2 -q ${OUTDIR}/results/*_blast_results.txt >> ${OUTDIR}/blast_results.txt

echo "Done. $(tail -n +2 ${OUTDIR}/presence_absence.txt | wc -l) haplotype rows, $(tail -n +2 ${OUTDIR}/presence_absence.txt | cut -f1 | sort -u | wc -l) samples in presence_absence.txt"
echo "Status by label:"
tail -n +2 ${OUTDIR}/presence_absence.txt | cut -f2,3 | sort | uniq -c
