#!/bin/bash
#SBATCH -p cpu-g2 --account=stergachislab
#SBATCH --job-name=seq_depth_norm
#SBATCH --time=1-00:00:00
#SBATCH --cpus-per-task=4
#SBATCH --output seq_depth_norm_%j.out
#SBATCH --mem=16G
#SBATCH --mail-user=tt02@uw.edu
#SBATCH --mail-type=END,FAIL

# Sequencing depth normalization using CRAM files directly
# Generates ~200 random regions total across all chromosomes,
# counts mapped reads per region per sample.

# generate ~200 random 1004bp regions
# extract chromosome sizes for chr1-22 from the reference FAI
awk '$1 ~ /^chr[0-9]+$/ && $1 !~ /^chr[0-9]+_/ {print $1"\t"$2}' \
/mmfs1/gscratch/stergachislab/HPRC/illumina/GRCh38_full_analysis_set_plus_decoy_hla.fa.fai \
> /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/chrom.sizes

# generate 9 random 1004bp regions per chromosome (~198 total across 22 chromosomes)
> /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/random_regions.bed
while read chr size; do
bedtools random -l 1004 -n 10 -g <(echo -e "$chr\t$size") >> /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/random_regions.bed
done < /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/chrom.sizes

sort -k1,1 -k2,2n /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/random_regions.bed \
-o /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/random_regions.bed

echo "Generated regions per chromosome:"
cut -f1 /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/random_regions.bed | sort | uniq -c

# count mapped reads per region per sample from CRAMs
echo -e "chr\tstart\tend\tcount\tsample" > /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/all_random_counts.txt

while read sample; do
while read chr start end rest; do
count=$(samtools view -c -F 4 \
        -T /mmfs1/gscratch/stergachislab/HPRC/illumina/GRCh38_full_analysis_set_plus_decoy_hla.fa \
        /mmfs1/gscratch/stergachislab/HPRC/illumina/${sample}.final.cram \
        "${chr}:${start}-${end}")
echo -e "${chr}\t${start}\t${end}\t${count}\t${sample}"
done < /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/random_regions.bed \
> /mmfs1/gscratch/stergachislab/HPRC/illumina/seq_depth_norm/${sample}_random_counts.txt

echo "$sample done"
done < /mmfs1/gscratch/stergachislab/HPRC/illumina/sample_list.txt
