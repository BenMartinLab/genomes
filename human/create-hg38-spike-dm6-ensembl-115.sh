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

echo "Merging human genome hg38 (GRCh38.p14 release 115 from Ensembl) with fruit fly genome dm6 (BDGP6.54 release 115 from Ensembl)"

cd "$script_dir"
mkdir -p hg38-spike-dm6-ensembl-115
rm -rf hg38-spike-dm6-ensembl-115/*
cd hg38-spike-dm6-ensembl-115/

cp "${genomes_path}/human/hg38-ensembl-115/hg38.fa" .
samtools faidx hg38.fa
cp "${genomes_path}/human/hg38-ensembl-115/hg38.cdna.fa" .
samtools faidx hg38.cdna.fa
cp "${genomes_path}/fruit_fly/dm6-ensembl-115/dm6.fa" .
sed -r -i.bak 's/(^>[^ ]*)/\1_fly/g' dm6.fa
samtools faidx dm6.fa
cp "${genomes_path}/fruit_fly/dm6-ensembl-115/dm6.cdna.fa" .
sed -r -i.bak 's/(^>[^ ]*)/\1_fly/g' dm6.cdna.fa
samtools faidx dm6.cdna.fa

cp "${genomes_path}/human/hg38-ensembl-115/hg38.gtf" .
cp "${genomes_path}/fruit_fly/dm6-ensembl-115/dm6.gtf" .
mv dm6.gtf dm6.gtf.bak
awk -F '\t' -v OFS="\t" '$0 !~ /#!/ {$1=$1"_fly"; print $0}' \
    dm6.gtf.bak \
    > dm6.gtf

cat hg38.fa \
    dm6.fa \
    > hg38-spike-dm6.fa
samtools faidx hg38-spike-dm6.fa
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    hg38-spike-dm6.fa \
    > hg38-spike-dm6.chrom.sizes
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    hg38.fa \
    > hg38.chrom.sizes
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    dm6.fa \
    > dm6.chrom.sizes
cat hg38.cdna.fa \
    dm6.cdna.fa \
    > hg38-spike-dm6.cdna.fa
samtools faidx hg38-spike-dm6.cdna.fa

cat hg38.gtf \
    dm6.gtf \
    > hg38-spike-dm6.gtf

rm dm6.fa.bak
rm dm6.cdna.fa.bak
rm dm6.gtf.bak

###############################################################################
# Custom genome files
###############################################################################

echo "Creating custom human genome files with fruit fly spike-in"

"${genomes_path}"/transcripts-genes.sh --quiet hg38-spike-dm6.gtf

mkdir -p slamseq
"${genomes_path}"/slamdunk-bed.sh --quiet --output slamseq/hg38-spike-dm6-slamdunk.bed hg38-spike-dm6.gtf

"${genomes_path}"/active-transcripts.sh --quiet hg38-spike-dm6.fa hg38-spike-dm6.gtf
samtools faidx hg38-spike-dm6-active-transcripts.fa
