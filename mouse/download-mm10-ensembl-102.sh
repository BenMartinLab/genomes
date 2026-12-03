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
# Download genome
###############################################################################

echo "Downloading mouse genome mm10 (GRCm38.p6 release 102 from Ensembl)"

cd "$script_dir"
mkdir -p mm10-ensembl-102
rm -rf mm10-ensembl-102/*
cd mm10-ensembl-102

wget https://ftp.ensembl.org/pub/release-102/fasta/mus_musculus/dna/Mus_musculus.GRCm38.dna.primary_assembly.fa.gz
wget https://ftp.ensembl.org/pub/release-102/fasta/mus_musculus/cdna/Mus_musculus.GRCm38.cdna.all.fa.gz
wget https://ftp.ensembl.org/pub/release-102/gtf/mus_musculus/Mus_musculus.GRCm38.102.gtf.gz
wget https://hgdownload.gi.ucsc.edu/goldenPath/mm10/database/chromAlias.txt.gz

echo "Decompressing files"
gunzip ./*.gz

###############################################################################
# Filter chromosomes and use 'chrX' for chromosome names
###############################################################################

echo "Filtering mouse FASTA file"
python "${genomes_path}/filter-chromosome.py" \
  --white "${script_dir}/mouse-chromosome-white-list.txt" \
  Mus_musculus.GRCm38.dna.primary_assembly.fa \
  Mus_musculus.GRCm38.dna.primary_assembly.filtered.fa
python "${genomes_path}/replace-chromosome.py" --delete \
  --mapping chromAlias.txt \
  Mus_musculus.GRCm38.dna.primary_assembly.filtered.fa \
  mm10.fa
samtools faidx mm10.fa
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    mm10.fa \
    > mm10.chrom.sizes
mv Mus_musculus.GRCm38.cdna.all.fa mm10.cdna.fa
samtools faidx mm10.cdna.fa

echo "Filtering mouse GTF file"
python "${genomes_path}/filter-chromosome.py" \
  --white "${script_dir}/mouse-chromosome-white-list.txt" \
  Mus_musculus.GRCm38.102.gtf \
  Mus_musculus.GRCm38.102.filtered.gtf
python "${genomes_path}/replace-chromosome.py" --delete \
  --mapping chromAlias.txt \
  Mus_musculus.GRCm38.102.filtered.gtf \
  mm10.gtf

rm Mus_musculus.GRCm38.dna.primary_assembly.fa
rm Mus_musculus.GRCm38.dna.primary_assembly.filtered.fa
rm Mus_musculus.GRCm38.102.gtf
rm Mus_musculus.GRCm38.102.filtered.gtf
rm chromAlias.txt

###############################################################################
# Custom genome files
###############################################################################

echo "Creating custom mouse genome files"

"${genomes_path}"/transcripts-genes.sh --quiet mm10.gtf

mkdir -p slamseq
"${genomes_path}"/slamdunk-bed.sh --quiet --output slamseq/mm10-slamdunk.bed mm10.gtf

"${genomes_path}"/active-transcripts.sh --quiet mm10.fa mm10.gtf
samtools faidx mm10-active-transcripts.fa
