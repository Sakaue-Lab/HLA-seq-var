#!/bin/bash
#SBATCH -p cpu-g2 --account=stergachislab
#SBATCH --job-name=bowtie_align_p_HG03579
#SBATCH --time=7-00:00:00
#SBATCH --cpus-per-task=8
#SBATCH --output bowtie_align_p_HG03579.out
#SBATCH --mem=60G
#SBATCH --mail-user=tt02@uw.edu
#SBATCH --mail-type=END,FAIL

sample="HG03579"

# single end
# bowtie2 -x /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/hg38_custom_bowtie2 \
#   -U /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq/${sample}_single.fastq.gz \
#   -p 8 | \
#   samtools sort -@ 4 -T /tmp/${sample}_bowtie2_se -o /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bowtie2_single.bam
# 
# samtools index /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bowtie2_single.bam
# 
# samtools idxstats /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bowtie2_single.bam | grep custom_chr

# pair end
bowtie2 -x /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/hg38_custom_bowtie2 \
-1 /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq/${sample}_R1.fastq.gz \
-2 /mmfs1/gscratch/stergachislab/HPRC/illumina/fastq/${sample}_R2.fastq.gz \
-p 8 | \
samtools sort -@ 4 -T /tmp/${sample}_bowtie2_pe -o /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bowtie2_pair.bam

samtools index /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bowtie2_pair.bam

samtools idxstats /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bowtie2_pair.bam | grep custom_chr
