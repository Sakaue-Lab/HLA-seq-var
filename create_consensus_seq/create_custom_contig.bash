#!/bin/bash
SEQVAR_DIR="${SEQVAR_DIR:-$HOME/seq-var}"   # folder holding out_fa/consensus_majority.fa (see HERV_sequence_analysis.bash)

wget https://ftp.ncbi.nlm.nih.gov/genomes/all/GCA/000/001/405/GCA_000001405.15_GRCh38/seqs_for_alignment_pipelines.ucsc_ids/GCA_000001405.15_GRCh38_no_alt_analysis_set.fna.gz
gunzip GCA_000001405.15_GRCh38_no_alt_analysis_set.fna.gz
# rename
mv GCA_000001405.15_GRCh38_no_alt_analysis_set.fna hg38.fa

# append custom consensus sequence
echo ">custom_chr" >> hg38.fa
cat ${SEQVAR_DIR}/out_fa/consensus_majority.fa | grep -v "^>" >> hg38_custom.fa

# check that it exists
samtools faidx hg38_custom.fa
grep custom_chr hg38_custom.fa.fai

# Index for BWA 
bwa index hg38_custom.fa

##### try custom consensus sequence without the last 3 bases (last three are -)
# Remove custom_chr from the end
awk '/^>custom_chr/{exit} {print}' hg38_custom.fa > hg38_custom_1005.fa

# Append trimmed consensus
echo ">custom_chr" >> hg38_custom_1005.fa
cat ${SEQVAR_DIR}/out_fa/consensus_majority.fa | grep -v "^>" | tr -d '\n' | rev | cut -c4- | rev >> hg38_custom_1005.fa
echo "" >> hg38_custom_1005.fa

# Index and check the length is 1004
samtools faidx hg38_custom_1004.fa
grep custom_chr hg38_custom_1004.fa.fai