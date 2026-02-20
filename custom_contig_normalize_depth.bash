#!/bin/bash

# step1. generate random 1004bp regions across 22 chromosomes
# extract chromosome sizes from hg38 
awk '$1 ~ /^chr[0-9]+$/ {print $1"\t"$2}' hg38_custom_1004.fa.fai > chrom.sizes

# generate 20 random regions per chromosome
while read chr size; do
  bedtools random -l 1004 -n 20 -g <(echo -e "$chr\t$size") >> random_regions.bed ## creates random_regions.bed to be used downstream
done < chrom.sizes

sort -k1,1 -k2,2n random_regions.bed -o random_regions.bed
# summary / check that there are 20 regions per chromosome
cut -f1 random_regions.bed | sort | uniq -c

# step2. count mapped reads to custom contig

echo "Sample,Mapped_Reads" > /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/custom_mapped_reads.csv

for bam in /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/*_bwa_pair_1004.bam; do
  sample=$(basename "$bam" _bwa_pair_1004.bam)
  mapped=$(samtools view -c -F 4 "$bam" custom_chr)
  echo "$sample,$mapped" >> /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/custom_mapped_reads.csv ## output: custom_mapped_reads.csv
done

# step3. count mapped reads in random region for each sample

for bam in /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/*_bwa_pair_1004.bam; do 
  sample=$(basename "$bam" _bwa_pair_1004.bam)
  echo "Processing $sample..."

  while read chr start end rest; do
    count=$(samtools view -c -F 4 "$bam" "${chr}:${start}-${end}")
    echo "$chr $start $end $count $sample"
  done < random_regions.bed >> /mmfs1/gscratch/stergachislab/HPRC/custom-hg38/all_random_counts.txt ## output: all_random_counts.txt

  echo "$sample done"
done

# run .R script for Gaussian mixture model and figures


#####################
# test for one sample:
# sample="HG03579"
# bam="/mmfs1/gscratch/stergachislab/HPRC/custom-hg38/out-illumina-bam/${sample}_bwa_pair_1004.bam"
# 
# # count reads mapped for custom contig
# customcontig_reads=$(samtools view -c -F 4 $bam custom_chr)
# echo "custom contig reads: $customcontig_reads"
# 
# # count reads mapped to those random regions
# while read chr start end rest; do
#   samtools view -c -F 4 $bam "${chr}:${start}-${end}"
# done < random_regions.bed > ${sample}_random_counts.txt
# 
# # average counts in random regions across ALL chromosomes (20*22)
# avg_random=$(awk '{sum+=$1; n++} END {print sum/n}' ${sample}_random_counts.txt)
# echo "Avg random region reads: $avg_random"
# 
# # normalize (the custom contig reads)/(averaged reads across all chromosomes)
# normalized=$(echo "$customcontig_reads $avg_random" | awk '{if($2>0) print $1/$2; else print "NA"}')
# echo "Normalized depth: $normalized"