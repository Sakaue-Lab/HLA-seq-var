# verily workbench 2.0

Notes: dsub jobs can be submitted on Rstudio terminal; no need to download hg38 reference genome locally

Run once: 
* create custom hg38 reference with consensus sequence `create_custom_contig.bash` -> upload to bucket (gsutil ls -l gs://hg38-custom-ref-wb-halcyon-onion-351/hg38-custom/). Requires `consensus_majority.fa` file previously generated on Klone.
* generate 20 random regions per chromosome with `generate_random_regions.bash`, later used for normalizing depth of custom contig reads
* optional: `bash create_sample_list.bash 10` to generate a list of 10 samples (with cram files) to be analyzed in the main pipeline.

Main pipeline: 
1. `submit_cram_to_fastq.bash` convert cram files to fastq, directly saving output to bucket (gsutil ls -l gs://hg38-custom-ref-wb-halcyon-onion-351/fastq/). 
Requires `sample_list.txt` for extract samples of interest (`sample_list.txt`) on the verily platform. Runs samples in parallel with dsub, so we need to use samtools from docker image.
2. `submit_bwa_align.bash` map fastq files with custom reference to bam, index bam, count custom contig reads, and reads of randomly generated regions. 
3. `merge_read_counts.bash` combine custom contig read counts and random region read counts into one file 
4. ``seq_depth_normalize.R` normalize custom contig read counts by median of median, apply gaussian mixture model and produce histogram