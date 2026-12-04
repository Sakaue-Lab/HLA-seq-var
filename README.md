# DQ-LTR13 insertion analysis in AllofUs Biobank

Here we genotype the DQ-LTR13 insertion upstream of HLA-DQB1 from short-read WGS data in HPRC and AllofUs biobank. 
We extract a 1004 bp consensus of the insertion from 18 HPRC haplotype assemblies, append it to hg38 as a custom contig, and classify insertion dosage from depth-normalized read counts using a Gaussian mixture model (details in supplementary methods).
We expand this analysis to AllofUs biobank in 20,247 participants across five HLA-linked autoimmune disease cohorts and their shared controls (seropositive RA, SLE, MS, celiac disease, T1D).

## Repository layout

```
create_consensus_seq/                  MAFFT alignment of 18 HPRC haplotype sequences, 1,004 bp
                                       consensus, appended to hg38 as the custom contig
HPRC/assembly-blast/                   BLAST of the consensus against HPRC haplotype assemblies
                                       to obtain assembly-based (truth) insertion genotypes
HPRC/full_cram_pipeline/               CRAM download -> FASTQ -> BWA realignment to the custom
                                       reference, random-region read counts for depth normalization
HPRC/gmm_herv_insertion.R              Gaussian mixture model classifying insertion dosage from
                                       normalized custom-contig depth (33 donors)
AllofUs_workbench2.0/
  extract_sample_phenotype/            Case definitions for the five autoimmune diseases, autoimmune
                                       exclusion list, ancestry-matched shared controls, demographics
  random_region_normalization/         Random-region read counts from CRAMs (dsub) for depth
                                       normalization
  alt_contig_pipeline/                 Read counts in the two chr6 ALT regions carrying the insertion,
                                       normalization, two-stage Gaussian mixture model, histograms
  full_cram_pipeline/                  Realignment of the validation subset to the custom reference
                                       with the chr6 ALT contigs removed
  download_per_chr_genotype/           Hail export of the WGS callset to per-chromosome PLINK files
```
