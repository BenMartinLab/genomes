#!/usr/bin/env bash
#SBATCH --account=def-bmartin
#SBATCH --time=03:00:00
#SBATCH --cpus-per-task=4
#SBATCH --mem=8G
#SBATCH --output=create-spikein-all-%A.out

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
Create all genomes with spike-in.

    *** Please run "download-all.sh" before running this script. ***

Usage: $script_name [options] -- [extra args passed to parallel]

Options:
  -j, --jobs      INT        Number of jobslots for parallel (default: \$SLURM_CPUS_PER_TASK or 4)
  --jl, --joblog  FILE       Logfile for executed jobs. (default: create-spikein-all.log)
  -d, --dry-run              Print commands but do not execute
  -h, --help                 Show this help

Everything after '--' or any unknown option is passed directly to parallel.

Example:
  sbatch --cpus-per-task=8 $script_name
  $script_name --jobs 8

END_OF_HELP
}

###############################################################################
# Default values
###############################################################################

jobs="${SLURM_CPUS_PER_TASK:-4}"
joblog=create-spikein-all.log
dry_run=false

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

Job log:     $joblog
Jobs:        $jobs
Dry-run:     $dry_run


END_OF_PARAMETER_LOG

###############################################################################
# Execute command
###############################################################################

parallel_dryrun=()
parallel_joblob=(--joblog "$joblog")
parallel_resume=()
parallel_results=(--results create-spikein-all-logs)
if [[ -f "$joblog" ]] && ! [[ "$dry_run" == true ]]; then
    parallel_resume=(--resume-failed)
fi
if [[ "$dry_run" == true ]]; then
    parallel_dryrun=(--dry-run)
    parallel_joblob=()
    parallel_resume=()
    parallel_results=()
fi
cd "$script_dir"
parallel \
    --jobs "$jobs" \
    "${parallel_results[@]}" \
    "${parallel_dryrun[@]}" \
    "${parallel_joblob[@]}" \
    "${parallel_resume[@]}" \
    "${extra_parameters[@]}" \
    :::: < <(
        find . -type f -name "create-*-spike-*.sh" \
            -not -name "$script_name" | \
            sed 's|^\./||'
    )
log
log

if [[ "$dry_run" == true ]]; then
    log "Dry-run mode enabled — command not executed."
    exit 0
fi
