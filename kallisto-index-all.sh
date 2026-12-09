#!/usr/bin/env bash
#SBATCH --account=def-bmartin
#SBATCH --time=03:00:00
#SBATCH --cpus-per-task=8
#SBATCH --mem=20G
#SBATCH --output=kallisto-index-all-%A.out

set -euo pipefail

log() {
    printf '%s\n' "$*" >&2
}
log_block() {
    cat >&2
}

###############################################################################
# Script name detection (SLURM-friendly)
###############################################################################

script_path="${BASH_SOURCE[0]}"
if [[ "$(basename "$script_path")" == "slurm_script" && -n "${SLURM_JOB_ID:-}" ]]; then
    script_path="$(scontrol show job "$SLURM_JOB_ID" \
        | awk -F= '/Command=/ {print $2; exit}')"
fi
script_name="$(basename "$script_path")"
script_dir="$(dirname "$(realpath "$script_path")")"

###############################################################################
# Help text
###############################################################################

show_help() {
    cat << END_OF_HELP
Run 'kallisto index' for all supported genomes.

Usage: $script_name [options]

Options:
  -t, --threads   INT        Threads (default: \$SLURM_CPUS_PER_TASK or 1)
  -j, --jobs      INT        Number of jobslots for parallel (default: 4)
  --jl, --joblog  FILE       Logfile for executed jobs. (default: kallisto-index-all.log)
  -d, --dry-run              Print commands but do not execute
  -h, --help                 Show this help

Example:
  sbatch --cpus-per-task=8 $script_name
  $script_name --jobs 8

END_OF_HELP
}

###############################################################################
# Default values
###############################################################################

threads="${SLURM_CPUS_PER_TASK:-1}"
jobs=4
joblog=kallisto-index-all.log
dry_run=false

###############################################################################
# Manual argument parsing (safe, collision-free)
###############################################################################

extra_parameters=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        -t|--threads)
            threads="$2"
            shift 2
            ;;
        --threads=*)
            threads="${1#--threads=}"
            shift
            ;;
        -j|-P|--jobs|--max-procs)
            jobs="$2"
            shift 2
            ;;
        --jobs=*)
            jobs="${1#--jobs=}"
            shift
            ;;
        --max-procs=*)
            jobs="${1#--max-procs=}"
            shift
            ;;
        --jl|--joblog)
            joblog="$2"
            shift 2
            ;;
        --joblog=*)
            joblog="${1#--joblog=}"
            shift
            ;;
        -d|--dry-run)
            dry_run=true
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        --)
            shift
            extra_parameters+=("$@")
            break
            ;;
        *)
            # Unknown argument → passthrough
            extra_parameters+=("$1")
            shift
            ;;
    esac
done

###############################################################################
# Validate arguments
###############################################################################

# Nothing to do.

###############################################################################
# Execution blocks for parallel
###############################################################################

kallisto_index() {
    local _directory="$1"
    local _genome="$2"
    local _directory_basename
    _directory="${script_dir}/${_directory}"
    _directory_basename=$(basename "$_directory")

    cd_cmd=(
        cd "$_directory"
    )
    if [[ -n "${SLURM_TMPDIR}" ]]; then
        tmpdir_parameters=(--tmp "${SLURM_TMPDIR}/${_directory_basename}")
    fi
    cmd=(
        "${script_dir}/kallisto-index.sh"
        --threads "$threads_per_job"
        "${tmpdir_parameters[@]}"
        -i "kallisto/$_genome.idx"
        "$_genome.fa"
    )

    log "Commands:"
    log "  ${cd_cmd[*]}"
    log "  ${cmd[*]}"
    log

    if [[ "$dry_run" == true ]]; then
        return
    fi

    "${cd_cmd[@]}"
    mkdir -p kallisto
    "${cmd[@]}"
}

kallisto_cdna() {
    local _directory="$1"
    local _genome="$2"
    kallisto_index "$_directory" "${_genome}.cdna"
}

kallisto_active_transcripts() {
    local _directory="$1"
    local _genome="$2"
    kallisto_index "$_directory" "${_genome}-active-transcripts"
}

###############################################################################
# Number of threads per job
###############################################################################

threads_per_job=$(((threads + jobs - 1) / jobs))

###############################################################################
# Logging + SLURM metadata + environment dump
###############################################################################

log_block << END_OF_SLURM_LOG
------------------------------------------------------------
$script_name started at: $(date)
Host: $(hostname)
User: $USER
Script: $script_name

SLURM metadata:
  Job ID:        ${SLURM_JOB_ID:-N/A}
  Array Task ID: ${SLURM_ARRAY_TASK_ID:-N/A}
  CPUs:          ${SLURM_CPUS_PER_TASK:-N/A}
  Node:          ${SLURM_NODELIST:-N/A}
END_OF_SLURM_LOG
if [[ ${debug:-} == true ]]; then
    log "Environment dump:"
    log "$(env | sort)"
fi
log_block << END_OF_PARAMETER_LOG
------------------------------------------------------------

Job log:         $joblog
Threads:         $threads
Threads per job: $threads_per_job
Jobs:            $jobs
Dry-run:         $dry_run


END_OF_PARAMETER_LOG


# Export for use with parallel.
export -f log
export -f kallisto_index
export -f kallisto_cdna
export -f kallisto_active_transcripts
parallel_env=(
    script_dir
    threads_per_job
    dry_run
)
export "${parallel_env[@]}"

###############################################################################
# Execute command
###############################################################################

parallel_joblob=(--joblog "$joblog")
parallel_resume=()
parallel_results=(--results kallisto-index-all-logs)
if [[ -f "$joblog" ]] && ! [[ "$dry_run" == true ]]; then
    parallel_resume=(--resume-failed)
fi
if [[ "$dry_run" == true ]]; then
    parallel_joblob=()
    parallel_resume=()
    parallel_results=()
fi
# kallisto_cdna does not work for hg38-ribosomal-dna
parallel \
    --jobs "$jobs" \
    "${parallel_results[@]}" \
    --colsep " " \
    "${parallel_joblob[@]}" \
    "${parallel_resume[@]}" \
    --env log,kallisto_index,kallisto_cdna,kallisto_active_transcripts,"$(printf "%s," "${parallel_env[@]}")" \
    "{1} {2} {3}" \
    << 'END_OF_JOBS'
kallisto_cdna fruit_fly/dm6-ensembl-102 dm6
kallisto_cdna fruit_fly/dm6-ensembl-115 dm6
kallisto_cdna fruit_fly/dm6-spike-sacCer3-ensembl-115 dm6-spike-sacCer3
kallisto_cdna human/hg38-ensembl-115 hg38
kallisto_cdna human/hg38-spike-dm6-ensembl-115 hg38-spike-dm6
kallisto_cdna mouse/mm10-ensembl-102 mm10
kallisto_cdna mouse/mm10-spike-dm6-ensembl-102 mm10-spike-dm6
kallisto_cdna yeast/sacCer3-ensembl-115 sacCer3
kallisto_active_transcripts fruit_fly/dm6-ensembl-102 dm6
kallisto_active_transcripts fruit_fly/dm6-ensembl-115 dm6
kallisto_active_transcripts fruit_fly/dm6-spike-sacCer3-ensembl-115 dm6-spike-sacCer3
kallisto_active_transcripts human/hg38-ensembl-115 hg38
kallisto_active_transcripts human/hg38-ribosomal-dna hg38
kallisto_active_transcripts human/hg38-spike-dm6-ensembl-115 hg38-spike-dm6
kallisto_active_transcripts human/hg38-spike-dm6-ribosomal-dna hg38-spike-dm6
kallisto_active_transcripts mouse/mm10-ensembl-102 mm10
kallisto_active_transcripts mouse/mm10-spike-dm6-ensembl-102 mm10-spike-dm6
kallisto_active_transcripts yeast/sacCer3-ensembl-115 sacCer3
END_OF_JOBS
log
log

if [[ "$dry_run" == true ]]; then
    log "Dry-run mode enabled — command not executed."
    exit 0
fi


