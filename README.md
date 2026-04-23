# HLA-seq-var
simple overview of current pipeline:

* `create_consensus_seq/` (analyze 18 sequences to produce a consensus sequence; download hg38 reference, add consensus sequence as an additional contig)
* `hprc_samples/full_cram_pipeline` (test custom reference on short-read sequencing samples: download cram files -> fastq -> BWA mapping)
* `hprc_samples/subset_cram_pipeline` (subset cram files with MAPQ filter -> fastq -> BWA mapping)
* `hprc_samples/gmm_herv_insertion.R` Gaussian mixture model for classification of HERV insertion (normalize custom contig read depth with `hprc_samples/full_cram_pipeline/seq_depth_normalize.q`)
* HPRC samples: 15 samples with and 15 samples without the insertion

* AllofUs samples: 