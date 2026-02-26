#!/bin/bash
#SBATCH -p ckpt-all --account=stergachislab
#SBATCH --job-name=cram_to_fastq
#SBATCH --time=7-00:00:00
#SBATCH --cpus-per-task=8
#SBATCH --output cram_to_fastq_%a.out
#SBATCH --mem=60G
#SBATCH --mail-user=tt02@uw.edu
#SBATCH --mail-type=END,FAIL
#SBATCH --array=1-11

sample=$(sed -n "${SLURM_ARRAY_TASK_ID}p" /mmfs1/gscratch/stergachislab/HPRC/illumina/sample_list.txt)
echo "Processing sample: ${sample}"


samtools sort -n -@ 8 \
  -T /mmfs1/gscratch/stergachislab/HPRC/illumina/tmp/${sample}_namesort \
  --reference /mmfs1/gscratch/stergachislab/HPRC/illumina/GRCh38_full_analysis_set_plus_decoy_hla.fa \
  /mmfs1/gscratch/stergachislab/HPRC/illumina/${sample}.final.cram | \
  samtools fastq -@ 8 \
  -1 /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq/${sample}_R1.fastq.gz \
  -2 /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq/${sample}_R2.fastq.gz \
  -0 /dev/null -s /dev/null

echo "Finished sample: ${sample}"

