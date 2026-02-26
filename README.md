# HLA-seq-var
simple overview of current pipeline:

1. `HERV_sequence_analysis.bash`; `consensus_seq.R` (analyze 18 sequences to produce a consensus sequence to use as a custom contig)
2. `create_custom_contig.bash` (download hg38 reference, add consensus sequence as an additional chromosome to create a custom hg38 reference)
3. `illumina_files_for_alignment.bash`; `cram_to_fastq.bash` (to test custom reference on short-read sequencing samples, download cram files and convert to fastq to be mapped with BWA)
4. `bwa_indexing.bash` (BWA/Bowtie indexing and alignment)
5. `gmm_herv_insertion.R` Gaussian mixture model for classification of HERV insertion (normalize custom contig read depth with `custom_contig_normalize_depth.bash`)
* HPRC samples: 15 samples with and 15 samples without the insertion
* AllofUs samples: 