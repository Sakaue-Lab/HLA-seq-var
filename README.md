# DQ-LTR13 insertion analysis in AllofUs Biobank

Overview of the pipeline: 

HPRC samples:

* `create_consensus_seq/` (analyze 18 HPRC haplotype sequences to produce a consensus sequence; download hg38 reference, add consensus sequence as an additional contig)

* `HPRC/assembly-blast` (BLAST the consensus against HPRC haplotype assemblies to obtain truth insertion calls)

* `HPRC/full_cram_pipeline` (test custom reference on short-read sequencing samples: download cram files -> fastq -> BWA mapping; random-region read counts for depth normalization)

* `HPRC/gmm_herv_insertion.R` (Gaussian mixture model for classification of HERV insertion dosage from normalized custom contig read depth)


AllofUs samples: seropositive RA, SLE, MS, celiac disease, T1D cases with shared ancestry-matched controls, 20,247 total participants

* `AllofUs_workbench2.0/extract_sample_phenotype` (select cases for five autoimmune diseases and ancestry-matched controls from the CDR)

* `AllofUs_workbench2.0/random_region_normalization` (random-region read counts from cram files for depth normalization)

* `AllofUs_workbench2.0/alt_contig_pipeline` (count reads in the two chr6 ALT regions homologous to the insertion, normalize, classify dosage with a Gaussian mixture model)

* `AllofUs_workbench2.0/full_cram_pipeline` (realign a validation subset to the custom reference: cram -> fastq -> BWA mapping)

* `AllofUs_workbench2.0/download_per_chr_genotype` (export the short-read WGS callset to per-chromosome PLINK files)

