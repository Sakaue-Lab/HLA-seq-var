# CRAM → FASTQ → BWA-MEM2 alignment to custom reference


## Overview

This pipeline subsets All of Us whole-genome CRAM files to extract
multi-mapped and unmapped reads (MAPQ \>0), then realigns them to a
custom reference genome using BWA-MEM2. It also calculates sequencing
depth normalization counts from random genomic regions, which is used
later downstream to normalize the custom contig read counts.

**Pipeline steps:**

| Step | Script | What it does | Compute |
|----|----|----|----|
| 1 | `01_create_sample_list_by_ancestry.bash` | Select N samples per ancestry (AFR, AMR, EAS) | Local |
| 2a | `02_submit_subset_cram_to_fastq.bash` | Extract multi-mapped + unmapped reads → paired FASTQ | n1-highmem-16, 500GB SSD |
| 2b | `02_submit_seq_depth_norm_subset.bash` | Count mapped reads in random regions (normalization) | n1-standard-4, 200GB SSD |
| 3 | `03_submit_bwa_align_subset.bash` | BWA-MEM2 align FASTQs to custom reference → BAM + custom contig counts | n1-highmem-16, 500GB SSD |
| 4 | `04_cleanup_subset.bash` | Delete intermediate FASTQ and BAM files from GCS | Local |

**Dependencies:** Step 3 requires step 2a to complete. Steps 2a and 2b
are independent of each other.

**GCS bucket:** `gs://cloned-hg38-custom-ref-wb-cordial-walnut-9234`

**Key GCS directories:**

| Path | Contents |
|----|----|
| `fastq_subset/` | Intermediate paired FASTQs (`{id}_R1.fastq.gz`, `{id}_R2.fastq.gz`) |
| `bam_subset/` | Aligned BAMs (`{id}_bwa_pair_1004.bam`) |
| `normalize_depth/` | Random region counts (`{id}_random_counts.txt`) and custom contig counts (`{id}_custom_reads_subset.txt`) |
| `logs/` | dsub job logs |

## Example: Full run with 105 samples

``` bash
# 1. Create sample list (35 per ancestry = 105 total) 
# complete_custom_reads_ids.txt to exclude these samples that have been processed
# output: sample_list.txt
bash 01_create_sample_list_by_ancestry.bash 35 completed_custom_reads_ids.txt

# 2. Submit CRAM->FASTQ and normalization (STOP workbench/Rstudio for 2-3 hours)
# both jobs can be submitted in parallel
bash 02_submit_subset_cram_to_fastq.bash sample_list.txt
bash 02_submit_seq_depth_norm_subset.bash sample_list.txt

# 3. Check if cram to fastq is done
dstat --provider google-batch --project ${GOOGLE_PROJECT} --location us-central1 \
  --users 'rstudio' --status 'RUNNING'

# 4. If no jobs running, submit this bash script to output a few .txt file with id's of completed fastq/bam/custom contig/random reads. 
# submit BWA align step
bash extract_completed_sample_ids.bash 
bash 03_submit_bwa_align_subset.bash 
# if some jobs have been interrupted or cancelled, can pass file with sample id's to run
# bash 03_submit_bwa_align_subset.bash completed_fastq_paired_ids.txt

# 5. Come back after 6.5-7 hours, check job progress, and clean up files
dstat --provider google-batch --project ${GOOGLE_PROJECT} --location us-central1 \
  --users 'rstudio' --status 'RUNNING'
  
# occassionally some samples may take up to 10-12 hours!
# identifies missing/with bam, fastq, and customcontig. Use the output with_bam.txt for removal. this can be done iteratively as more jobs finish.
bash extract_completed_sample_ids.bash sample_list.txt

# can pass a text file to remove specifc samples (for example, if there are a couple of jobs that are taking an unusual long time to run, you can delete the other sample's intermediate files in the meantime). otherwise default to sample_list.txt
bash 04_cleanup_subset.bash with_custom_contig.txt
```

## Post-processing: merge counts and GMM classification

After all jobs complete, merge the random and custom read counts into a
single table, normalize the custom contig reads by sequencing depth, and
classify samples using a Gaussian Mixture Model (GMM).

### Step 5: Merge read counts

Downloads `{id}_random_counts.txt` and `{id}_custom_reads_subset.txt`
from GCS, computes the median-of-medians across 22 autosomes for random
counts, and merges everything into one TSV. NA if sample is missing

``` bash
# Merge into a single TSV (output: 03_27_2026_completed_herv.tsv)
Rscript 05_merge_read_counts.R all_completed_ids.txt 03_27_2026_completed_herv.tsv
```

### Step 6: Normalize and GMM classification

Reads the merged TSV from step 5, filters for samples with both random
and custom read counts, normalizes custom reads by sequencing depth, and
fits GMM to classify sample haplotype.

``` bash
# better done manually. 
Rscript 06_normalize_and_gmm.R 03_27_2026_completed_herv.tsv
```

## Other helpful tips:

### Check which samples completed each step

Outputs text file lists of samples that have been completed for each
step.

``` bash
bash extract_completed_sample_ids.bash sample_list.txt
```

This outputs:

| File | Description |
|----|----|
| `completed_fastq_paired_ids.txt` | Samples with both R1 + R2 FASTQs |
| `fastq_missing_from_rerun_list.txt` | Samples in rerun list without completed FASTQs |
| `completed_bam_ids.txt` | Samples with BAM files |
| `completed_random_counts_ids.txt` | Samples with random region counts |
| `completed_custom_reads_ids.txt` | Samples with custom contig read counts |
| `bam_without_custom_reads.txt` | Samples with BAM but missing custom read counts |

### Create a rerun list

``` bash
# Find samples that need to be rerun (in sample_list but not completed)
bash filter_sample_list.bash sample_list.txt completed_fastq_paired_ids.txt > rerun_list.txt

# Resubmit just those samples
bash 02_submit_subset_cram_to_fastq.bash rerun_list.txt
```

### Resubmit failed FASTQ jobs

``` bash
# Check what's missing
bash extract_completed_sample_ids.bash rerun_list.txt

# Resubmit missing ones
bash 02_submit_subset_cram_to_fastq.bash fastq_missing_from_rerun_list.txt
```

### Delete ALL jobs

``` bash
dstat --provider google-batch --project wb-cordial-walnut-9234 --location us-central1 --users 'rstudio' --status 'RUNNING' --full 2>/dev/null | grep 'job-id:' | awk '{print $2}' | while read jobid; do ddel --provider google-batch --project wb-cordial-walnut-9234 --location us-central1 --jobs "${jobid}" --users 'rstudio'; done
```

## Notes

- **dsub jobs run on separate GCP VMs** — they keep running even if you
  close the workbench. You only need the workbench open to submit/check
  jobs.
- **Job names:** Step 2a = `fq-{id}`, Step 2b = `norm-{id}`, Step 3 =
  `bwa-{id}`. Prefixes were shortened so the sample ID is visible in GCP
  Batch (long names get truncated).
- All submit scripts (2a, 2b, 3) accept a sample list file as an
  argument and default to `sample_list.txt`.
- **Regular VMs:** All scripts use standard (non-preemptible) VMs to
  avoid jobs being killed by GCP.
