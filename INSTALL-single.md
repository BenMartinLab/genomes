# Installing genomes scripts on Alliance Canada

> [!TIP]
> This documentation is to handle a single genome. To handle all genomes, please refer to [INSTALL.md](INSTALL.md)

### Steps

1. [Prepare working environment](#prepare-working-environment)
2. [Downloading genomes](#Downloading-genomes)
3. [Genomes with spike-in](#Genomes-with-spike-in)
4. [Creating indexes for bowtie2, STAR, etc...](#Creating-indexes-for-bowtie2-STAR-etc)
   1. [Bowtie2](#Bowtie2)
   2. [STAR](#STAR)
   3. [Kallisto](#kallisto)
5. [Creating pipeline specific files](#Creating-pipeline-specific-files)
   1. [PRO-seq](#pro-seq)
      1. [Create TSS list from GTF](#Create-TSS-list-from-GTF)
      2. [Create transcript list from GTF](#Create-transcript-list-from-GTF)

## Prepare working environment

Add genomes scripts folder to your PATH.

```shell
export PATH=/project/def-bmartin/genomes:$PATH
```

## Downloading genomes

Run the desired download script. For example:

```shell
/project/def-bmartin/genomes/human/download-hg38-ensembl-115.sh
```

## Genomes with spike-in

Run the desired script. For example:

```shell
/project/def-bmartin/genomes/human/create-hg38-spike-dm6-ensembl-115.sh
```

## Creating indexes for bowtie2, STAR, etc...

Move to the desired genome.

> [!IMPORTANT]
> Change `human/hg38-ensembl-115` by the genome you want to use.

```shell
cd /project/def-bmartin/genomes/human/hg38-ensembl-115
```

Set genome name in a variable. It can be a genome with spike-in like `hg38-spike-dm6`.

> [!IMPORTANT]
> Change `hg38` by the genome you want to use.

```shell
genome=hg38
```

#### Bowtie2

```shell
mkdir bowtie2
sbatch bowtie2-build.sh $genome.fa bowtie2/$genome
```

#### STAR

> [!NOTE]
> If `star-index.sh` job fails due to memory, change the value of `--mem`.

```shell
sbatch --mem=40G star-index.sh \
    --genomeDir star \
    --genomeFastaFiles $genome.fa \
    --sjdbGTFfile $genome.gtf
```

#### Kallisto

```shell
mkdir kallisto
sbatch kallisto-index.sh -i kallisto/$genome.cdna.idx $genome.cdna.fa
sbatch kallisto-index.sh -i kallisto/$genome-active-transcripts.idx \
    $genome-active-transcripts.fa
```

> [!NOTE]
> For Human ribosomal DNA genomes, do not run kallisto-index.sh on CDNA as they don't exists

```shell
mkdir kallisto
sbatch kallisto-index.sh -i kallisto/$genome-active-transcripts.idx \
    $genome-active-transcripts.fa
```

## Creating pipeline specific files

### PRO-seq

Add PRO-seq scripts folder to your PATH.

```shell
export PATH=/project/def-bmartin/scripts/proseq:$PATH
```

Move to desired genome.

> [!IMPORTANT]
> Change `human/hg38-ensembl-115` by the genome you want to use.

```shell
cd /project/def-bmartin/genomes
cd human/hg38-ensembl-115
```

Set genome name in a variable. It can be a genome with spike-in like `hg38-spike-dm6`.

> [!IMPORTANT]
> Change `hg38` by the genome you want to use.

```shell
genome=hg38
```

Create sub-folder for PRO-seq specific files.

```shell
mkdir -p proseq
```

#### Create TSS list from GTF

```shell
rm -f proseq/$genome.gtf
awk '$0 !~ /#!/' $genome.gtf > "proseq/${genome}.gtf"
create-tss-list.sh -g "proseq/${genome}.gtf"
```

<details>

<summary>
If the `create-tss-list.sh` command fails due to memory usage, you can run it using `sbatch`.
</summary>

```shell
sbatch create-tss-list.sh -g "proseq/${genome}.gtf"
```

</details>

#### Create transcript list from GTF

```shell
create-transcript-list.sh \
    -g $genome.gtf \
    -f transcript \
    -s transcript_id \
    -t gene_name \
    -d proseq \
    -a gene_biotype
```

<details>

<summary>
If the `create-transcript-list.sh` command fails due to memory usage, you can run it using `sbatch`.
</summary>

```shell
sbatch create-transcript-list.sh \
    -g $genome.gtf \
    -f transcript \
    -s transcript_id \
    -t gene_name \
    -d proseq \
    -a gene_biotype
```

</details>
