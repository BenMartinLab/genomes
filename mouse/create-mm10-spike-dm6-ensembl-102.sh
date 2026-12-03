#!/usr/bin/env bash

set -euo pipefail

###############################################################################
# Load modules on Alliance clusters
###############################################################################

if [[ -n "$CC_CLUSTER" ]]
then
  module purge
  module load StdEnv/2023
  module load samtools/1.22.1
  module load python/3.12.4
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

echo "Merging mouse genome mm10 (GRCm38.p6 release 102 from Ensembl) with fruit fly genome dm6 (BDGP6.28 release 102 from Ensembl)"

cd "$script_dir"
mkdir -p mm10-spike-dm6-ensembl-102
rm -rf mm10-spike-dm6-ensembl-102/*
cd mm10-spike-dm6-ensembl-102/

cp "${genomes_path}/mouse/mm10-ensembl-102/mm10.fa" .
samtools faidx mm10.fa
cp "${genomes_path}/mouse/mm10-ensembl-102/mm10.cdna.fa" .
samtools faidx mm10.cdna.fa
cp "${genomes_path}/fruit_fly/dm6-ensembl-102/dm6.fa" .
sed -r -i.bak 's/(^>[^ ]*)/\1_fly/g' dm6.fa
samtools faidx dm6.fa
cp "${genomes_path}/fruit_fly/dm6-ensembl-102/dm6.cdna.fa" .
sed -r -i.bak 's/(^>[^ ]*)/\1_fly/g' dm6.cdna.fa
samtools faidx dm6.cdna.fa

cp "${genomes_path}/mouse/mm10-ensembl-102/mm10.gtf" .
cp "${genomes_path}/fruit_fly/dm6-ensembl-102/dm6.gtf" .
mv dm6.gtf dm6.gtf.bak
awk -F '\t' -v OFS="\t" '$0 !~ /#!/ {$1=$1"_fly"; print $0}' \
    dm6.gtf.bak \
    > dm6.gtf

cat mm10.fa \
    dm6.fa \
    > mm10-spike-dm6.fa
samtools faidx mm10-spike-dm6.fa
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    mm10-spike-dm6.fa \
    > mm10-spike-dm6.chrom.sizes
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    mm10.fa \
    > mm10.chrom.sizes
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    dm6.fa \
    > dm6.chrom.sizes
cat mm10.cdna.fa \
    dm6.cdna.fa \
    > mm10-spike-dm6.cdna.fa
samtools faidx mm10-spike-dm6.cdna.fa

cat mm10.gtf \
    dm6.gtf \
    > mm10-spike-dm6.gtf

rm dm6.fa.bak
rm dm6.cdna.fa.bak
rm dm6.gtf.bak

###############################################################################
# Custom genome files
###############################################################################

echo "Creating custom mouse genome files with fruit fly spike-in"

"${genomes_path}"/transcripts-genes.sh --quiet mm10-spike-dm6.gtf

mkdir -p slamseq
"${genomes_path}"/slamdunk-bed.sh --quiet --output slamseq/mm10-spike-dm6-slamdunk.bed mm10-spike-dm6.gtf

"${genomes_path}"/active-transcripts.sh --quiet mm10-spike-dm6.fa mm10-spike-dm6.gtf
samtools faidx mm10-spike-dm6-active-transcripts.fa
