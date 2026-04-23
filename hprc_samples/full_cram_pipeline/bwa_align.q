#!/bin/bash
#SBATCH -p cpu-g2 --account=stergachislab
#SBATCH --job-name=bwa_align
#SBATCH --time=7-00:00:00
#SBATCH --cpus-per-task=8
#SBATCH --output=bwa_align_%A_%a.out
#SBATCH --mem=120G
#SBATCH --mail-user=tt02@uw.edu
#SBATCH --mail-type=END,FAIL
#SBATCH --array=1-8   # change to match number of samples

# requires sample list, each row one sample, no headers
sample=$(sed -n "${SLURM_ARRAY_TASK_ID}p" /mmfs1/gscratch/stergachislab/HPRC/illumina/sample_list.txt)

echo "Processing sample: ${sample}"

mkdir -p /mmfs1/gscratch/stergachislab/HPRC/illumina/tmp

### paired end
bwa-mem2 mem -t 8 hg38_custom_1004.fa \
  /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq/${sample}_R1.fastq.gz \
  /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq/${sample}_R2.fastq.gz | \
  samtools sort -@ 4 \
  -T /mmfs1/gscratch/stergachislab/HPRC/illumina/tmp/${sample}_illumina \
  -o /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bwa_pair_1004.bam

samtools index /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bwa_pair_1004.bam

samtools idxstats /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bwa_pair_1004.bam | grep custom_chr

echo "Finished sample: ${sample}"