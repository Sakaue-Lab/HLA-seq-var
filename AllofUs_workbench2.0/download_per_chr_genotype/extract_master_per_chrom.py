#!/usr/bin/env python3
"""
extract_master_per_chrom.py — Hail per-chromosome PLINK export for the
multi-disease master cohort (cases + 8331 controls).

  * biallelic (SNPs + indels both allowed)
  * call_rate >= 0.95   (recomputed on the subset, not the whole-cohort ACAF)
  * HWE p-value >= 1e-6 (recomputed on the subset)

Env vars expected (AoU workbench sets the first three automatically):
  GOOGLE_PROJECT
  WORKSPACE_BUCKET
  WGS_ACAF_THRESHOLD_SPLIT_HAIL_PATH (optional override of MT path)

CLI args:
  --chroms       comma-separated, e.g. chr1,chr2,chrX   (required)
  --samples-uri  gs:// path to master_sample_list.txt (FID\\tIID, no header)
  --out-prefix   gs:// path prefix; output is <prefix>_<chrom>.{bed,bim,fam}
  --coalesce     partitions per chrom for export      (default 2000)
"""
import argparse
import os
import sys

_SPARK_OVERRIDES = [
    "--conf spark.network.timeout=800s",
    "--conf spark.rpc.askTimeout=800s",
    "--conf spark.rpc.lookupTimeout=800s",
    "--conf spark.executor.heartbeatInterval=120s",
    "--conf spark.sql.broadcastTimeout=3600",
    "--conf spark.broadcast.blockSize=16m",
]
_existing = os.environ.get("PYSPARK_SUBMIT_ARGS", "").strip()
if _existing.endswith("pyspark-shell"):
    _existing = _existing[:-len("pyspark-shell")].strip()
os.environ["PYSPARK_SUBMIT_ARGS"] = (
    " ".join(_SPARK_OVERRIDES + ([_existing] if _existing else []))
    + " pyspark-shell"
)

import hail as hl


def parse_args():
    p = argparse.ArgumentParser()
    p.add_argument("--chroms", required=True,
                   help="comma-separated chromosomes, e.g. chr1,chr2,chrX")
    p.add_argument("--samples-uri", default=None,
                   help="gs:// path to master_sample_list.txt (FID\\tIID)")
    p.add_argument("--out-prefix", default=None,
                   help="gs:// output prefix; suffix _<chrom>.{bed,bim,fam} appended")
    p.add_argument("--mt-path", default=None,
                   help="override WGS_ACAF_THRESHOLD_SPLIT_HAIL_PATH")
    p.add_argument("--coalesce", type=int, default=200,
                   help="naive_coalesce partition count per chrom (low = faster driver-side merge)")
    return p.parse_args()


def main():
    args = parse_args()

    google_project = os.environ["GOOGLE_PROJECT"]
    bucket = os.environ["WORKSPACE_BUCKET"]
    mt_path = args.mt_path or os.environ.get(
        "WGS_ACAF_THRESHOLD_SPLIT_HAIL_PATH"
    )
    samples_uri = args.samples_uri or f"{bucket}/disease_pheno_master/master_sample_list.txt"
    out_prefix  = args.out_prefix  or f"{bucket}/disease_pheno_master/master_pca_filt"

    chroms = [c.strip() for c in args.chroms.split(",") if c.strip()]

    hl.init(
        default_reference="GRCh38",
        spark_conf={
            "spark.hadoop.fs.gs.requester.pays.mode": "CUSTOM",
            "spark.hadoop.fs.gs.requester.pays.buckets": "vwb-aou-datasets-controlled",
            "spark.hadoop.fs.gs.requester.pays.project.id": google_project,
            # Bump the default 120s future timeouts -- big chroms (chr1-6) cross
            # 120s during broadcast/RPC handshakes and the driver bails out
            # while the executors are still running.
            "spark.sql.broadcastTimeout":         "3600",  # seconds; default 300
            "spark.network.timeout":              "800s",  # default 120s
            "spark.rpc.askTimeout":               "800s",  # default 120s
            "spark.rpc.lookupTimeout":            "800s",
            "spark.executor.heartbeatInterval":   "120s",  # must be < network.timeout
        },
    )
    print(f"Hail:        {hl.__version__}",        flush=True)
    print(f"MT:          {mt_path}",               flush=True)
    print(f"Samples:     {samples_uri}",           flush=True)
    print(f"Out prefix:  {out_prefix}",            flush=True)
    print(f"Chroms:      {chroms}",                flush=True)
    print(f"Coalesce:    {args.coalesce}",         flush=True)

    # Confirm Spark timeout configs actually landed on the live SparkContext.
    # If these read back as 120s / 300s, the executors will still time out.
    _sc = hl.spark_context()
    for k in ("spark.network.timeout",
              "spark.rpc.askTimeout",
              "spark.sql.broadcastTimeout",
              "spark.executor.heartbeatInterval"):
        print(f"  {k} = {_sc.getConf().get(k, '<unset>')}", flush=True)

    # ---- load MT, subset to master sample list ----
    mt = hl.read_matrix_table(mt_path)
    samples = (
        hl.import_table(samples_uri, no_header=True, impute=False,
                        types={"f0": hl.tstr, "f1": hl.tstr})
          .key_by("f1")
    )
    mt = mt.filter_cols(hl.is_defined(samples[mt.s]))
    n_cols = mt.count_cols()
    print(f"Samples after keep: {n_cols}", flush=True)

    # ---- per-chrom loop ----
    for chrom in chroms:
        out = f"{out_prefix}_{chrom}"
        print(f"=== {chrom} -> {out} ===", flush=True)

        mt_c = hl.filter_intervals(
            mt, [hl.parse_locus_interval(chrom, reference_genome="GRCh38")]
        )
        mt_c = mt_c.naive_coalesce(args.coalesce)

        # biallelic (SNPs + indels)
        mt_c = mt_c.filter_rows(hl.len(mt_c.alleles) == 2)

        # cohort-recomputed variant QC
        mt_c = hl.variant_qc(mt_c)
        mt_c = mt_c.filter_rows(
            (mt_c.variant_qc.call_rate >= 0.95) &
            (mt_c.variant_qc.p_value_hwe >= 1e-6)
        )

        hl.export_plink(mt_c, out, fam_id=mt_c.s, ind_id=mt_c.s)
        print(f"{chrom} done.", flush=True)

    print("All requested chromosomes done.", flush=True)


if __name__ == "__main__":
    sys.exit(main())
