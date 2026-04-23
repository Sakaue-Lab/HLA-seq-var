# HLA-seq-var
simple overview of current pipeline:

1. `create_consensus_seq/HERV_sequence_analysis.bash`; `create_consensus_seq/consensus_seq.R` (analyze 18 sequences to produce a consensus sequence to use as a custom contig)
2. `create_consensus_seq/create_custom_contig.bash` (download hg38 reference, add consensus sequence as an additional chromosome to create a custom hg38 reference)
3. `hprc_samples/full_cram_pipeline` (to test custom reference on short-read sequencing samples, download cram files and convert to fastq to be mapped with BWA)
4. `hprc_samples/subset_cram_pipeline` (to test custom reference on short-read sequencing samples using subsetted cram files with MAPQ filter)
5. `hprc_samples/gmm_herv_insertion.R` Gaussian mixture model for classification of HERV insertion (normalize custom contig read depth with `hprc_samples/full_cram_pipeline/seq_depth_normalize.q`)
* HPRC samples: 15 samples with and 15 samples without the insertion
    * Full CRAM pipeline: `hprc_samples/full_cram_pipeline/`
    * Subset CRAM pipeline: `hprc_samples/subset_cram_pipeline/`
* AllofUs samples: 