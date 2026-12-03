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

echo "Downloading human genome hg38 (GRCh38.p14 release 115 from Ensembl)"

cd "$script_dir"
mkdir -p hg38-ensembl-115
rm -rf hg38-ensembl-115/*
cd hg38-ensembl-115

wget https://ftp.ensembl.org/pub/release-115/fasta/homo_sapiens/dna/Homo_sapiens.GRCh38.dna_sm.primary_assembly.fa.gz
wget https://ftp.ensembl.org/pub/release-115/fasta/homo_sapiens/cdna/Homo_sapiens.GRCh38.cdna.all.fa.gz
wget https://ftp.ensembl.org/pub/release-115/gtf/homo_sapiens/Homo_sapiens.GRCh38.115.gtf.gz
wget https://hgdownload.soe.ucsc.edu/goldenPath/hg38/database/chromAlias.txt.gz

echo "Decompressing files"
gunzip ./*.gz

###############################################################################
# Filter chromosomes and use 'chrX' for chromosome names
###############################################################################

echo "Filtering human FASTA file"
python "${genomes_path}/filter-chromosome.py" \
  --white "${script_dir}/human-chromosome-white-list.txt" \
  Homo_sapiens.GRCh38.dna_sm.primary_assembly.fa \
  Homo_sapiens.GRCh38.dna_sm.primary_assembly.filtered.fa
python "${genomes_path}/replace-chromosome.py" --delete \
  --mapping chromAlias.txt \
  Homo_sapiens.GRCh38.dna_sm.primary_assembly.filtered.fa \
  hg38.fa
samtools faidx hg38.fa
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    hg38.fa \
    > hg38.chrom.sizes
mv Homo_sapiens.GRCh38.cdna.all.fa hg38.cdna.fa
samtools faidx hg38.cdna.fa

echo "Filtering human GTF file"
python "${genomes_path}/filter-chromosome.py" \
  --white "${script_dir}/human-chromosome-white-list.txt" \
  Homo_sapiens.GRCh38.115.gtf \
  Homo_sapiens.GRCh38.115.filtered.gtf
python "${genomes_path}/replace-chromosome.py" --delete \
  --mapping chromAlias.txt \
  Homo_sapiens.GRCh38.115.filtered.gtf \
  hg38.gtf

rm Homo_sapiens.GRCh38.dna_sm.primary_assembly.fa
rm Homo_sapiens.GRCh38.dna_sm.primary_assembly.filtered.fa
rm Homo_sapiens.GRCh38.115.gtf
rm Homo_sapiens.GRCh38.115.filtered.gtf
rm chromAlias.txt

###############################################################################
# Custom genome files
###############################################################################

echo "Creating custom human genome files"

"${genomes_path}"/transcripts-genes.sh --quiet hg38.gtf

mkdir -p slamseq
"${genomes_path}"/slamdunk-bed.sh --quiet --output slamseq/hg38-slamdunk.bed hg38.gtf

"${genomes_path}"/active-transcripts.sh --quiet hg38.fa hg38.gtf
samtools faidx hg38-active-transcripts.fa
