# Installing genomes scripts on Alliance Canada

### Steps

1. [Prepare working environment](#prepare-working-environment)
2. [Installing of the scripts](#Installing-of-the-scripts)
   1. [Change directory to `project` folder](#Change-directory-to-project-folder)
   2. [Clone repository](#Clone-repository)
3. [Updating scripts](#Updating-scripts)
4. [Install dependencies](#install-dependencies)
   1. [GffRead](#gffread)
5. [Downloading genomes](#Downloading-genomes)
   1. [Download all genomes](#download-all-genomes)
   2. [Download a single genome](#download-a-single-genome)
6. [Genomes with spike-in](#Genomes-with-spike-in)
   1. [Create all genomes with spike-in](#create-all-genomes-with-spike-in)
7. [Creating indexes for bowtie2, STAR, etc...](#Creating-indexes-for-bowtie2-STAR-etc)
   1. [Bowtie2 index for all genomes](#bowtie2-index-for-all-genomes)
   2. [Kallisto index for all genomes](#kallisto-index-for-all-genomes)
   3. [Creating indexes for a single genome](#creating-indexes-for-a-single-genome)
      1. [Bowtie2](#Bowtie2)
      2. [STAR](#STAR)
      3. [Kallisto](#kallisto)
8. [Creating pipeline specific files](#Creating-pipeline-specific-files)
   1. [PRO-seq](#pro-seq)
   2. [Creating PRO-seq files for a single genome](#creating-pro-seq-files-for-a-single-genome)
      1. [Create TSS list from GTF](#Create-TSS-list-from-GTF)
      2. [Create transcript list from GTF](#Create-transcript-list-from-GTF)

## Prepare working environment

Add genomes scripts folder to your PATH.

```shell
export PATH=/project/def-bmartin/genomes:$PATH
```

## Installing of the scripts

### Change directory to project folder

```shell
cd /project/def-bmartin
```

### Clone repository

```shell
git clone https://github.com/BenMartinLab/genomes.git
```

## Updating scripts

Go to the genomes scripts folder and run `git pull`.

```shell
cd /project/def-bmartin/genomes
git pull
```

## Install dependencies

Move to genomes scripts directory.

```shell
cd /project/def-bmartin/genomes
```

### GffRead

```shell
git clone https://github.com/gpertea/gffread gffread_sources
cd gffread_sources
git checkout v0.12.9
make release
cp gffread ../gffread
cd ..
rm -rf gffread_sources
rm -rf gclib
```

## Downloading genomes

### Download all genomes

Use `tmux` or any terminal multiplexers before running download to minimize failures.
See https://docs.alliancecan.ca/wiki/Prolonging_terminal_sessions/en

```shell
download-all.sh
```

Once the script completes, check the joblog to make sure that jobs completed normally.
Check the columns `Exitval` and `Signal` which should both be 0.

```shell
less download-all.log
```

If any jobs failed, you can rerun the script to relaunch any failed jobs.

```shell
download-all.sh
```

### Download a single genome

<details>

<summary>
Show details
</summary>

Run the desired download script. For example:

```shell
/project/def-bmartin/genomes/human/download-hg38-ensembl-115.sh
```

</details>

## Genomes with spike-in

### Create all genomes with spike-in

```shell
sbatch create-spikein-all.sh
```

Once the script completes, check the joblog to make sure that jobs completed normally.
Check the columns `Exitval` and `Signal` which should both be 0.

```shell
less create-spikein-all.log
```

If any jobs failed, you can rerun the script to relaunch any failed jobs.

```shell
sbatch create-spikein-all.sh
```

### Create a single genome with spike-in

<details>

<summary>
Show details
</summary>

Run the desired script. For example:

```shell
/project/def-bmartin/genomes/human/create-hg38-spike-dm6-ensembl-115.sh
```

</details>

## Creating indexes for bowtie2, STAR, etc...

### Bowtie2 index for all genomes

```shell
sbatch bowtie2-build-all.sh
```

Once the script completes, check the joblog to make sure that jobs completed normally.
Check the columns `Exitval` and `Signal` which should both be 0.

```shell
less bowtie2-build-all.log
```

If any jobs failed, you can rerun the script to relaunch any failed jobs.

```shell
sbatch bowtie2-build-all.sh
```

### STAR index for all genomes

```shell
star-index-all.sh
```

Once the script completes, check the job's `State` using seff.
For example, if you see a file name `star-index-all-123456.out` in the current directory, run:

```shell
seff 123456
```

If the `State` is not `COMPLETED (exit code 0)` you can try to rerun the job.

```shell
star-index-all.sh
```

You can also run just the jobs that failed. Use this command to know the indexes that failed.

```shell
seq 0 $(($(wc -l star-index-all-jobs.tsv) - 1)) | xargs -L 1 -I % seff 123456_% | grep -B 4 "State: FAILED"
```

### Kallisto index for all genomes

```shell
sbatch kallisto-index-all.sh
```

Once the script completes, check the joblog to make sure that jobs completed normally.
Check the columns `Exitval` and `Signal` which should both be 0.

```shell
less kallisto-index-all.log
```

If any jobs failed, you can rerun the script to relaunch any failed jobs.

```shell
sbatch kallisto-index-all.sh
```

### Creating indexes for a single genome

<details>

<summary>
Show details
</summary>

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

</details>

## Creating pipeline specific files

### PRO-seq

```shell
sbatch proseq-all.sh
```

Once the script completes, check the joblog to make sure that jobs completed normally.
Check the columns `Exitval` and `Signal` which should both be 0.

```shell
less proseq-all.log
```

If any jobs failed, you can rerun the script to relaunch any failed jobs.

```shell
sbatch proseq-all.sh
```

### Creating PRO-seq files for a single genome

<details>

<summary>
Show details
</summary>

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
</details>
