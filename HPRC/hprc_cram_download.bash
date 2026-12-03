#!/bin/bash
# example of downloading from aws

sample=HG00735
aws s3 --no-sign-request cp \
  s3://human-pangenomics/working/HPRC/$sample/raw_data/Illumina/child/$sample.final.cram \
  /mmfs1/gscratch/stergachislab/HPRC/illumina/

# index
samtools index /mmfs1/gscratch/stergachislab/HPRC/illumina/${sample}.final.cram

# Check the reference it was aligned to
samtools view -H /mmfs1/gscratch/stergachislab/HPRC/illumina/${sample}.final.cram | grep "^@SQ" | head -5

# Download the matching reference
wget http://ftp.1000genomes.ebi.ac.uk/vol1/ftp/technical/reference/GRCh38_reference_genome/GRCh38_full_analysis_set_plus_decoy_hla.fa

# Convert CRAM to FASTQ (forward and reverse stand)
# details in cram_to_fastq.q
