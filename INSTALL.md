# Installing genomes scripts on Alliance Canada

> [!TIP]
> To do any of these steps on a single genome, please refer to [INSTALL-single.md](INSTALL-single.md)

### Steps

1. [Prepare working environment](#prepare-working-environment)
2. [Installing of the scripts](#Installing-of-the-scripts)
   1. [Change directory to `project` folder](#Change-directory-to-project-folder)
   2. [Clone repository](#Clone-repository)
3. [Updating scripts](#Updating-scripts)
4. [Install dependencies](#install-dependencies)
   1. [GffRead](#gffread)
5. [Downloading genomes](#Downloading-genomes)
6. [Genomes with spike-in](#Genomes-with-spike-in)
7. [Creating indexes for bowtie2, STAR, etc...](#Creating-indexes-for-bowtie2-STAR-etc)
   1. [Bowtie2](#Bowtie2)
   2. [STAR](#STAR)
   3. [Kallisto](#kallisto)
8. [Creating pipeline specific files](#Creating-pipeline-specific-files)
   1. [PRO-seq](#pro-seq)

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

## Genomes with spike-in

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

## Creating indexes for bowtie2, STAR, etc...

### Bowtie2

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

### STAR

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

### Kallisto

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
