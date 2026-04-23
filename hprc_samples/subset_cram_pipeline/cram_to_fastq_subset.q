#!/bin/bash
#SBATCH -p ckpt-all --account=stergachislab
#SBATCH --job-name=cram_to_fastq_subset
#SBATCH --time=24:00:00
#SBATCH --cpus-per-task=8
#SBATCH --output=cram_to_fastq_subset_%a.out
#SBATCH --mem=30G
#SBATCH --mail-user=tt02@uw.edu
#SBATCH --mail-type=END,FAIL
#SBATCH --array=1-4

# Subset CRAM files by removing uniquely mapped reads (MAPQ > 0).
# Keeps: multi-mapped (MAPQ == 0) and unmapped reads.
# If either mate in a pair qualifies, both mates are kept.

mkdir -p /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq_subset /mmfs1/gscratch/stergachislab/HPRC/illumina/tmp

sample=$(sed -n "${SLURM_ARRAY_TASK_ID}p" /mmfs1/gscratch/stergachislab/HPRC/illumina/sample_list.txt)
echo "Processing sample: ${sample}"

# step 1: extract read names of multi-mapped (MAPQ==0) or unmapped reads
echo "Extracting multi-mapped/unmapped read names..."
samtools view --reference /mmfs1/gscratch/stergachislab/HPRC/illumina/GRCh38_full_analysis_set_plus_decoy_hla.fa \
  /mmfs1/gscratch/stergachislab/HPRC/illumina/${sample}.final.cram | \
  awk '($5 == 0) || (and($2, 4)) {print $1}' | \
  sort -u > /mmfs1/gscratch/stergachislab/HPRC/illumina/tmp/${sample}_subset_readnames.txt

echo "Found $(wc -l < /mmfs1/gscratch/stergachislab/HPRC/illumina/tmp/${sample}_subset_readnames.txt) unique read names"

# step 2: extract all reads matching those names (keeps both mates),
#          name-sort, and convert to paired FASTQ
echo "Extracting read pairs and converting to FASTQ..."
samtools view -h -N /mmfs1/gscratch/stergachislab/HPRC/illumina/tmp/${sample}_subset_readnames.txt \
  --reference /mmfs1/gscratch/stergachislab/HPRC/illumina/GRCh38_full_analysis_set_plus_decoy_hla.fa \
  /mmfs1/gscratch/stergachislab/HPRC/illumina/${sample}.final.cram | \
  samtools sort -n -@ 3 \
    -T /mmfs1/gscratch/stergachislab/HPRC/illumina/tmp/${sample}_namesort | \
  samtools fastq -@ 3 \
    -1 /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq_subset/${sample}_R1.fastq.gz \
    -2 /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq_subset/${sample}_R2.fastq.gz \
    -0 /dev/null -s /dev/null

# clean up
rm -f /mmfs1/gscratch/stergachislab/HPRC/illumina/tmp/${sample}_subset_readnames.txt

echo "Finished sample: ${sample}"
