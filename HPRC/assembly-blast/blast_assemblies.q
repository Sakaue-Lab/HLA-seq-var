#!/bin/bash
#SBATCH -p ckpt-all --account=stergachislab
#SBATCH --job-name=blast_herv
#SBATCH --time=1-00:00:00
#SBATCH --cpus-per-task=4
#SBATCH --output=blast_herv_%A_%a.out
#SBATCH --mem=16G
#SBATCH --array=1-230   # match: wc -l hprc_sample_list.txt (230 as of 2026-09-11)

SEQVAR_DIR="${SEQVAR_DIR:-$HOME/seq-var}"   # folder holding out_fa/consensus_majority.fa (see create_consensus_seq/)

# BLAST custom HERV contig against HPRC haplotype-resolved assemblies
#
# For each sample (one SLURM array task per sample):
#   1. Detect which haplotype labels exist for the sample:
#        trio-phased      mat / pat
#        non-trio phased  hap1 / hap2
#      Labels are carried through AS-IS (hap1/hap2 are NOT renamed to mat/pat;
#      they have no parental meaning for non-trio samples).
#   2. Decompress each haplotype assembly, build a BLAST db, BLAST
#      consensus_majority.fa against it
#   3. Write per-sample BLAST results and presence/absence calls
#      (LONG format: one row per haplotype -> sample, haplotype, status)
#
# Usage:
#   sbatch blast_assemblies.q                       # all samples
#   sbatch --array=127-230 blast_assemblies.q       # a subset (e.g. only new samples)

set -euo pipefail

# --- Load modules ---
module load stf/blast/2.12.0 2>/dev/null || module load BLAST+ 2>/dev/null || {
  echo "WARNING: Could not load BLAST module. Checking if blastn is in PATH..."
  if ! command -v blastn &>/dev/null; then
    echo "ERROR: BLAST+ not available. Load the module or install BLAST+."
    exit 1
  fi
}

# --- Setup ---
mkdir -p /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/results \
         /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}

# Get sample for this array task
SAMPLE=$(sed -n "${SLURM_ARRAY_TASK_ID}p" /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/hprc_sample_list.txt)
if [[ -z "${SAMPLE}" ]]; then
  echo "ERROR: No sample found for array index ${SLURM_ARRAY_TASK_ID}"
  exit 1
fi

echo "============================================"
echo "Sample: ${SAMPLE} (task ${SLURM_ARRAY_TASK_ID})"
echo "============================================"

# Check query exists
if [[ ! -f ${SEQVAR_DIR}/out_fa/consensus_majority.fa ]]; then
  echo "ERROR: Query file not found: ${SEQVAR_DIR}/out_fa/consensus_majority.fa"
  exit 1
fi

# Get query length for coverage calculation
QUERY_LEN=$(awk '/^[^>]/' ${SEQVAR_DIR}/out_fa/consensus_majority.fa | tr -d '\n' | wc -c)
echo "Query: consensus_majority.fa (${QUERY_LEN} bp)"
echo "Thresholds: pident >= 99%, query coverage >= 90%"
echo ""

# --- Initialize per-sample output files ---
echo -e "sample\thaplotype\tscaffold\tpident\tlength\tqstart\tqend\tsstart\tsend\tevalue\tstrand" \
  > /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/results/${SAMPLE}_blast_results.txt

# --- Detect haplotype labels present for this sample (mat/pat or hap1/hap2) ---
HAP_LABELS=$(ls /mmfs1/gscratch/stergachislab/HPRC/assemblies/${SAMPLE}_*_hprc_r2_*.fa.gz 2>/dev/null \
  | sed -E "s|.*/${SAMPLE}_||; s/_hprc_r2_.*//" | grep -xE 'mat|pat|hap1|hap2' | sort -u)

if [[ -z "${HAP_LABELS}" ]]; then
  echo "ERROR: No mat/pat or hap1/hap2 assembly found for ${SAMPLE}"
  exit 1
fi
echo "Haplotype labels found: $(echo ${HAP_LABELS} | tr '\n' ' ')"

declare -A STATUS

# --- Process each haplotype ---
for HAP_LABEL in ${HAP_LABELS}; do

  STATUS[${HAP_LABEL}]="absent"

  ASSEMBLY_PATH=$(ls /mmfs1/gscratch/stergachislab/HPRC/assemblies/${SAMPLE}_${HAP_LABEL}_hprc_r2_*.fa.gz 2>/dev/null | head -1)

  if [[ -z "${ASSEMBLY_PATH}" || ! -f "${ASSEMBLY_PATH}" ]]; then
    echo "  WARNING: No ${HAP_LABEL} assembly found for ${SAMPLE}, skipping."
    continue
  fi

  echo "--- ${HAP_LABEL} haplotype ---"
  echo "  Assembly: $(basename "${ASSEMBLY_PATH}")"

  # Decompress assembly to tmp
  if [[ "${ASSEMBLY_PATH}" == *.gz ]]; then
    gunzip -c "${ASSEMBLY_PATH}" > /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}.fa
  else
    cp "${ASSEMBLY_PATH}" /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}.fa
  fi

  # Build BLAST database
  echo "  Building BLAST database..."
  makeblastdb \
    -in /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}.fa \
    -dbtype nucl \
    -out /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}_db \
    > /dev/null 2>&1

  # Run BLAST
  echo "  Running BLAST..."
  blastn \
    -query ${SEQVAR_DIR}/out_fa/consensus_majority.fa \
    -db /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}_db \
    -outfmt "6 qseqid sseqid pident length mismatch gapopen qstart qend sstart send evalue bitscore sstrand" \
    -evalue 1e-5 \
    -num_threads ${SLURM_CPUS_PER_TASK} \
    -out /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}_blast_raw.txt \
    2>/dev/null

  # Parse results
  if [[ -s /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}_blast_raw.txt ]]; then
    while IFS=$'\t' read -r qseqid sseqid pident length mismatch gapopen qstart qend sstart send evalue bitscore sstrand; do
      echo -e "${SAMPLE}\t${HAP_LABEL}\t${sseqid}\t${pident}\t${length}\t${qstart}\t${qend}\t${sstart}\t${send}\t${evalue}\t${sstrand}" \
        >> /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/results/${SAMPLE}_blast_results.txt

      # Check presence thresholds (90% identity, 90% query coverage)
      qcov=$(awk -v l="${length}" -v ql="${QUERY_LEN}" 'BEGIN { printf "%.1f", (l/ql)*100 }')
      is_present=$(awk -v pi="${pident}" -v qc="${qcov}" 'BEGIN { print (pi >= 99 && qc >= 90) ? 1 : 0 }')

      if [[ "${is_present}" -eq 1 ]]; then
        STATUS[${HAP_LABEL}]="present"
        echo "  PRESENT on ${sseqid} (${pident}% id, ${length}bp, ${sstrand} strand, pos ${sstart}-${send})"
      fi
    done < /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}_blast_raw.txt

    # Report if hits exist but none passed threshold
    if [[ "${STATUS[${HAP_LABEL}]}" == "absent" ]]; then
      BEST_PIDENT=$(head -1 /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}_blast_raw.txt | cut -f3)
      BEST_LEN=$(head -1 /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}_blast_raw.txt | cut -f4)
      echo "  absent (best hit: ${BEST_PIDENT}% id, ${BEST_LEN}bp - below threshold)"
    fi
  else
    echo "  absent (no BLAST hits)"
  fi

  # Clean up tmp files for this haplotype
  rm -f /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}.fa \
       /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}_db.* \
       /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID}/${SAMPLE}_${HAP_LABEL}_blast_raw.txt

done

# Write presence/absence for this sample (long format, one row per haplotype, real labels kept)
: > /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/results/${SAMPLE}_presence_absence.txt
SUMMARY=""
for HAP_LABEL in ${HAP_LABELS}; do
  echo -e "${SAMPLE}\t${HAP_LABEL}\t${STATUS[${HAP_LABEL}]}" \
    >> /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/results/${SAMPLE}_presence_absence.txt
  SUMMARY="${SUMMARY}${HAP_LABEL}=${STATUS[${HAP_LABEL}]} "
done

echo ""
echo "=== ${SAMPLE} result: ${SUMMARY}==="

# Clean up tmp directory
rmdir /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/assembly-blast/tmp/${SLURM_ARRAY_TASK_ID} 2>/dev/null || true

echo "Done."
