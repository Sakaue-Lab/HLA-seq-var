#!/bin/bash
#SBATCH -p ckpt-all --account=stergachislab
#SBATCH --job-name=minimap_align_subset
#SBATCH --time=1-00:00:00
#SBATCH --cpus-per-task=12
#SBATCH --output=minimap_subset_%A_%a.out
#SBATCH --mem=60G
#SBATCH --mail-user=tt02@uw.edu
#SBATCH --mail-type=END,FAIL
#SBATCH --array=0-2

mkdir -p /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/minimap/bam_subset /mmfs1/gscratch/stergachislab/tmp

SAMPLES=(HG03540 HG00438 HG03579)
sample=${SAMPLES[$SLURM_ARRAY_TASK_ID]}
R1=/mmfs1/gscratch/stergachislab/HPRC/illumina/fastq_subset/${sample}_R1.fastq.gz
R2=/mmfs1/gscratch/stergachislab/HPRC/illumina/fastq_subset/${sample}_R2.fastq.gz

echo "Aligning ${sample}..."

# Remove any leftover temp files for this sample
rm -f /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/minimap/bam_subset/${sample}*.tmp*.bam

minimap2 -a -x sr -t 8 /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/hg38_custom_1004.mmi ${R1} ${R2} | \
  samtools sort -@ 4 -T /mmfs1/gscratch/stergachislab/tmp/${sample} -o /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/minimap/bam_subset/${sample}.bam

samtools index /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/minimap/bam_subset/${sample}.bam

echo "${sample} done"
