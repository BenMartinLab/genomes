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
# Download genome
###############################################################################

echo "Downloading yeast genome sacCer3 (R64-1-1 release 115 from Ensembl)"

cd "$script_dir"
mkdir -p sacCer3-ensembl-115
rm -rf sacCer3-ensembl-115/*
cd sacCer3-ensembl-115

wget https://ftp.ensembl.org/pub/release-115/fasta/saccharomyces_cerevisiae/dna/Saccharomyces_cerevisiae.R64-1-1.dna.toplevel.fa.gz
wget https://ftp.ensembl.org/pub/release-115/fasta/saccharomyces_cerevisiae/cdna/Saccharomyces_cerevisiae.R64-1-1.cdna.all.fa.gz
wget https://ftp.ensembl.org/pub/release-115/gtf/saccharomyces_cerevisiae/Saccharomyces_cerevisiae.R64-1-1.115.gtf.gz
wget https://hgdownload.gi.ucsc.edu/goldenPath/sacCer3/database/chromAlias.txt.gz

echo "Decompressing files"
gunzip ./*.gz

###############################################################################
# Filter chromosomes and use 'chrX' for chromosome names
###############################################################################

echo "Filtering yeast FASTA file"
python "${genomes_path}/filter-chromosome.py" \
  --white "${script_dir}/yeast-chromosome-white-list.txt" \
  Saccharomyces_cerevisiae.R64-1-1.dna.toplevel.fa \
  Saccharomyces_cerevisiae.R64-1-1.dna.toplevel.filtered.fa
python "${genomes_path}/replace-chromosome.py" --delete \
  --mapping chromAlias.txt \
  Saccharomyces_cerevisiae.R64-1-1.dna.toplevel.filtered.fa \
  sacCer3.fa
samtools faidx sacCer3.fa
awk '$0 ~ ">" {if (NR > 1) {print c;} c=0;printf substr($1,2,100) "\t"; } $0 !~ ">" {c+=length($0);} END { print c; }' \
    sacCer3.fa \
    > sacCer3.chrom.sizes
mv Saccharomyces_cerevisiae.R64-1-1.cdna.all.fa sacCer3.cdna.fa
samtools faidx sacCer3.cdna.fa

echo "Filtering yeast GTF file"
python "${genomes_path}/filter-chromosome.py" \
  --white "${script_dir}/yeast-chromosome-white-list.txt" \
  Saccharomyces_cerevisiae.R64-1-1.115.gtf \
  Saccharomyces_cerevisiae.R64-1-1.115.filtered.gtf
python "${genomes_path}/replace-chromosome.py" --delete \
  --mapping chromAlias.txt \
  Saccharomyces_cerevisiae.R64-1-1.115.filtered.gtf \
  sacCer3.gtf

rm Saccharomyces_cerevisiae.R64-1-1.dna.toplevel.fa
rm Saccharomyces_cerevisiae.R64-1-1.dna.toplevel.filtered.fa
rm Saccharomyces_cerevisiae.R64-1-1.115.gtf
rm Saccharomyces_cerevisiae.R64-1-1.115.filtered.gtf
rm chromAlias.txt

###############################################################################
# Custom genome files
###############################################################################

echo "Creating custom yeast genome files"

"${genomes_path}"/transcripts-genes.sh --quiet sacCer3.gtf

mkdir -p slamseq
"${genomes_path}"/slamdunk-bed.sh --quiet --output slamseq/sacCer3-slamdunk-tmp.bed sacCer3.gtf
bedtools slop -s -l 0 -r 250 \
    -i slamseq/sacCer3-slamdunk-tmp.bed \
    -g sacCer3.chrom.sizes \
    > slamseq/sacCer3-slamdunk.bed
rm slamseq/sacCer3-slamdunk-tmp.bed

"${genomes_path}"/active-transcripts.sh --quiet sacCer3.fa sacCer3.gtf
samtools faidx sacCer3-active-transcripts.fa
