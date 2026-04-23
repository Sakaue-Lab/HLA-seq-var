#!/bin/bash
#SBATCH -p ckpt-all --account=stergachislab
#SBATCH --job-name=bowtie_indexing
#SBATCH --time=7-00:00:00
#SBATCH --cpus-per-task=8
#SBATCH --output bowtie_index.out
#SBATCH --mem=60G
#SBATCH --mail-user=tt02@uw.edu
#SBATCH --mail-type=END,FAIL

bowtie2-build --threads 8 \
  /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/hg38_custom_1004.fa \
  /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/hg38_custom_1004_bowtie2
