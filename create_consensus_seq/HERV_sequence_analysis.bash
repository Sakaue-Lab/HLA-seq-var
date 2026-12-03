module load stf/bedtools/2.30.0
dir="/mmfs1/gscratch/stergachislab/HPRC/assemblies"
SEQVAR_DIR="${SEQVAR_DIR:-$HOME/seq-var}"   # working folder for the consensus build
workdir="${SEQVAR_DIR}"

files=(
  "$dir/HG00438_mat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG00621_pat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG00735_mat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG00741_mat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG01358_pat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG01928_pat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG01928_mat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG01952_mat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG01978_mat_hprc_r2_v1.1.0.fa.gz"
  "$dir/HG02074_mat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG02132_pat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG02132_mat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG02135_mat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG02486_mat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG02559_pat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG02886_pat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG03579_pat_hprc_r2_v1.0.1.fa.gz"
  "$dir/HG03579_mat_hprc_r2_v1.0.1.fa.gz"
)

chrom=(
  "HG00438#2#CM089191.1"
  "HG00621#1#CM087851.1"
  "HG00735#2#CM087888.1"
  "HG00741#2#CM087911.1"
  "HG01358#1#CM089055.1"
  "HG01928#1#CM088988.1"
  "HG01928#2#CM089004.1"
  "HG01952#2#CM087999.1"
  "HG01978#2#CM089273.1"
  "HG02074#2#JBHIGL010000008.1"
  "HG02132#1#CM086897.1"
  "HG02132#2#CM086908.1"
  "HG02135#2#CM088319.1"
  "HG02486#2#CM088219.1"
  "HG02559#1#CM088234.1"
  "HG02886#1#CM088086.1"
  "HG03579#1#CM088945.1"
  "HG03579#2#CM089288.1"
)

for i in "${!files[@]}"; do
  file="${files[$i]}"
  c="${chrom[$i]}"

  echo "Processing: $file  <->  $c"

  fa="${file%.gz}"          # drop .gz -> fa

  gunzip -c "$file" > "$fa"
  samtools faidx "$fa"      # creates $fa.fai

  bedtools getfasta \
    -fi "$fa" \
    -bed "$workdir/bed_file/${c}.bed" \
    -fo "$workdir/out_fa/${c}.fa"
done

# multiple sequence alignment MAFFT
mafft --auto combined.fa > combined.aln.fa

# analyze output in consensus_seq.R
