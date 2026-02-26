#!/bin/bash
#SBATCH -p ckpt-all --account=stergachislab
#SBATCH --job-name=bwa_indexing
#SBATCH --time=7-00:00:00
#SBATCH --cpus-per-task=2
#SBATCH --output bwa_index.out
#SBATCH --mem=60G
#SBATCH --mail-user=tt02@uw.edu
#SBATCH --mail-type=END,FAIL

#bwa index hg38_custom.fa
bwa-mem2 index hg38_custom_1004.fa
