#!/usr/bin/env bash
#SBATCH --account=def-bmartin
#SBATCH --time=03:00:00
#SBATCH --cpus-per-task=4
#SBATCH --mem=30G
#SBATCH --output=proseq-all-%A.out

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
script_dir="$(dirname "$script_path")"

###############################################################################
# Help text
###############################################################################

show_help() {
    cat << END_OF_HELP
Create genome files needed for the PRO-seq pipelines.

Usage: $script_name [options]

Options:
  -j, --jobs      INT        Number of jobslots for parallel (default: \$SLURM_CPUS_PER_TASK or 4)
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

jobs="${SLURM_CPUS_PER_TASK:-4}"
joblog=proseq-all.log
dry_run=false
proseq_dir=/project/def-bmartin/scripts/proseq

###############################################################################
# Manual argument parsing (safe, collision-free)
###############################################################################

extra_parameters=()

while [[ $# -gt 0 ]]; do
    case "$1" in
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
Jobs:            $jobs
Dry-run:         $dry_run


END_OF_PARAMETER_LOG

###############################################################################
# Execute command
###############################################################################

# Execution block for parallel.
create_proseq_files() {
    local _directory="$1"
    local _genome="$2"
    local _directory_basename
    _directory="${script_dir}/${_directory}"
    _directory_basename=$(basename "$_directory")

    local -a cd_cmd
    cd_cmd=(
        cd "$_directory"
    )
    local -a filter_gtf_cmd
    # shellcheck disable=SC2016
    filter_gtf_cmd=(
        awk '$0 !~ /#!/' "${_genome}.gtf"
    )
    local -a tss_list_cmd
    tss_list_cmd=(
        "${proseq_dir}/create-tss-list.sh"
        -g "proseq/${_genome}.gtf"
    )
    local -a transcript_list_cmd
    transcript_list_cmd=(
        "${proseq_dir}/create-transcript-list.sh"
        -g "$_genome.gtf" \
        -f transcript \
        -s transcript_id \
        -t gene_name \
        -d proseq \
        -a gene_biotype
    )

    log "Commands:"
    log "  ${cd_cmd[*]}"
    log "  ${filter_gtf_cmd[*]} > proseq/${_genome}.gtf"
    log "  ${tss_list_cmd[*]}"
    log "  ${transcript_list_cmd[*]}"
    log

    if [[ "$dry_run" == true ]]; then
        return
    fi

    "${cd_cmd[@]}"
    mkdir -p proseq
    rm -f "proseq/${_genome}.gtf"
    "${filter_gtf_cmd[@]}" > "proseq/${_genome}.gtf"
    "${tss_list_cmd[@]}"
    "${transcript_list_cmd[@]}"
}

# Export for use with parallel.
export -f log
export -f create_proseq_files
parallel_env=(
    script_dir
    dry_run
    proseq_dir
)
export "${parallel_env[@]}"

# Run jobs using parallel.
parallel_joblob=(--joblog "$joblog")
parallel_resume=()
parallel_results=(--results proseq-all-logs)
if [[ -f "$joblog" ]] && ! [[ "$dry_run" == true ]]; then
    parallel_resume=(--resume-failed)
fi
if [[ "$dry_run" == true ]]; then
    parallel_joblob=()
    parallel_resume=()
    parallel_results=()
fi
parallel \
    --jobs "$jobs" \
    "${parallel_results[@]}" \
    --colsep "\t" \
    "${parallel_joblob[@]}" \
    "${parallel_resume[@]}" \
    --env log,create_proseq_files,"$(printf "%s," "${parallel_env[@]}")" \
    "create_proseq_files {1} {2}" \
    < <(awk -F '\t' -v OFS='\t' 'NR > 1 {print $1,$2}' "${script_dir}/star-index-all.tsv")
log
log

if [[ "$dry_run" == true ]]; then
    log "Dry-run mode enabled — command not executed."
    exit 0
fi
