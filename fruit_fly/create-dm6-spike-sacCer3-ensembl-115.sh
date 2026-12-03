#!/usr/bin/env bash

set -euo pipefail

###############################################################################
# Load modules on Alliance clusters
###############################################################################

if [[ -n "$CC_CLUSTER" ]]
then
  module purge
  module load StdEnv/2023
  module load python/3.12.4
  module load samtools/1.22.1
  module load bedtools/2.31.0
fi
echo

###############################################################################
# Script name detection
###############################################################################

script_dir=$(dirname "$(readlink -f "$0")")
cd "$script_dir" || { echo "Folder $script_dir does not exists"; exit 1; }
genomes_path="${script_dir}/.."

###############################################################################
# Merge genomes
###############################################################################

echo "Merging fruit fly genome dm6 (BDGP6.54 release 115 from Ensembl) with yeast genome sacCer3 (R64-1-1 release 115 from Ensembl)"

cd "$script_dir"
mkdir -p dm6-spike-sacCer3-ensembl-115
rm -rf dm6-spike-sacCer3-ensembl-115/*
cd dm6-spike-sacCer3-ensembl-115/

cp "${genomes_path}/fruit_fly/dm6-ensembl-115/dm6.fa" .
samtools faidx dm6.fa
cp "${genomes_path}/fruit_fly/dm6-ensembl-115/dm6.cdna.fa" .
samtools faidx dm6.cdna.fa
cp "${genomes_path}/yeast/sacCer3-ensembl-115/sacCer3.fa" .
sed -r -i.bak 's/(^>[^ ]*)/\1_yeast/g' sacCer3.fa
samtools faidx sacCer3.fa
cp "${genomes_path}/yeast/sacCer3-ensembl-115/sacCer3.cdna.fa" .
sed -r -i.bak 's/(^>[^ ]*)/\1_yeast/g' sacCer3.cdna.fa
samtools faidx sacCer3.cdna.fa

cp "${genomes_path}/fruit_fly/dm6-ensembl-115/dm6.gtf" .
cp "${genomes_path}/yeast/sacCer3-ensembl-115/sacCer3.gtf" .
mv sacCer3.gtf sacCer3.gtf.bak
awk -F '\t' -v OFS="\t" '$0 !~ /#!/ {$1=$1"_yeast"; print $0}' \
    sacCer3.gtf.bak \
    > sacCer3.gtf

cat dm6.fa \
    sacCer3.fa \
    > dm6-spike-sacCer3.fa
samtools faidx dm6-spike-sacCer3.fa
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    dm6-spike-sacCer3.fa \
    > dm6-spike-sacCer3.chrom.sizes
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    dm6.fa \
    > dm6.chrom.sizes
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    sacCer3.fa \
    > sacCer3.chrom.sizes
cat dm6.cdna.fa \
    sacCer3.cdna.fa \
    > dm6-spike-sacCer3.cdna.fa
samtools faidx dm6-spike-sacCer3.cdna.fa

cat dm6.gtf \
    sacCer3.gtf \
    > dm6-spike-sacCer3.gtf

rm sacCer3.fa.bak
rm sacCer3.cdna.fa.bak
rm sacCer3.gtf.bak

###############################################################################
# Custom genome files
###############################################################################

echo "Creating custom fruit fly genome files with yeast spike-in"

"${genomes_path}"/transcripts-genes.sh --quiet dm6.gtf

mkdir -p slamseq
"${genomes_path}"/slamdunk-bed.sh --quiet --output slamseq/dm6-slamdunk-tmp.bed dm6.gtf
"${genomes_path}"/slamdunk-bed.sh --quiet --output slamseq/sacCer3-slamdunk-tmp.bed sacCer3.gtf
bedtools slop -s -l 0 -r 250 \
    -i slamseq/sacCer3-slamdunk-tmp.bed \
    -g sacCer3.chrom.sizes \
    > slamseq/sacCer3-slamdunk-slop.bed
cat slamseq/dm6-slamdunk-tmp.bed slamseq/sacCer3-slamdunk-slop.bed > slamseq/dm6-spike-sacCer3-slamdunk.bed
rm slamseq/dm6-slamdunk-tmp.bed
rm slamseq/sacCer3-slamdunk-tmp.bed
rm slamseq/sacCer3-slamdunk-slop.bed

"${genomes_path}"/active-transcripts.sh --quiet dm6-spike-sacCer3.fa dm6-spike-sacCer3.gtf
samtools faidx dm6-spike-sacCer3-active-transcripts.fa
