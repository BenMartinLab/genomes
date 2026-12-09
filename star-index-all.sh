#!/usr/bin/env bash
#SBATCH --account=def-bmartin
#SBATCH --time=03:00:00
#SBATCH --cpus-per-task=1
#SBATCH --mem=1G
#SBATCH --output=star-index-all-%A.out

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
Create STAR index for all supported genomes.

Usage: $script_name [options]

Options:
  -r, --relaunch             Relaunch failed previous jobs
  -c, --check                Check if previous jobs failed
  -d, --dry-run              Print commands but do not execute
  -h, --help                 Show this help

Example:
  $script_name

END_OF_HELP
}

###############################################################################
# Default values
###############################################################################

jobs_file=star-index-all-jobs.tsv
slurm_output_dir=star-index-all-logs
relaunch=false
check=false
dry_run=false

###############################################################################
# Manual argument parsing (safe, collision-free)
###############################################################################

extra_parameters=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        -r|--relaunch)
            relaunch=true
            shift
            ;;
        -c|--check)
            check=true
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

if [[ -f "$jobs_file" ]] && ! [[ "$relaunch" == true ]]; then
    # Enable check if nothing else to do.
    check=true
fi
if [[ "$slurm_output_dir" != /* ]]; then
    # Make slurm_output_dir absolute.
    slurm_output_dir="${script_dir}/${slurm_output_dir}"
fi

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

Jobs file:       $jobs_file
Output log dir:  $slurm_output_dir
Dry-run:         $dry_run


END_OF_PARAMETER_LOG

###############################################################################
# Execute command
###############################################################################

get_job_state() {
    local job_id=$1

    sacct \
        -j "$job_id" \
        --format=JobIDRaw,State \
        --parsable2 \
        --noheader |
        awk -F'|' -v id="$job_id" '$1 == id {print $2; exit}'
}

star_index() {
    local _directory="$1"
    local _genome="$2"
    local _memory="$3"
    local _directory_basename
    _directory_basename="$(basename "$_directory")"

    local -a cd_cmd
    cd_cmd=(
        cd "${_directory}"
    )
    local -a cmd
    cmd=(
        sbatch --parsable --mem="$_memory" --output "${slurm_output_dir}/${_directory_basename}-%A.out"
        "${script_dir}/star-index.sh"
        --genomeFastaFiles "${_genome}.fa"
        --genomeDir "star"
    )

    log "Commands:"
    log "  ${cd_cmd[*]}"
    log "  ${cmd[*]}"

    if [[ "$dry_run" == true ]]; then
        echo "0"
        return
    fi

    local job_id
    "${cd_cmd[@]}"
    job_id=$("${cmd[@]}")
    echo "$job_id"
}

if ! [[ "$dry_run" == true ]]; then
    mkdir -p "$slurm_output_dir"
fi

if ! [[ -f "$jobs_file" ]]; then
###############################################################################
# Launch jobs and create jobs file
###############################################################################
    if ! [[ "$dry_run" == true ]]; then
        printf "job_id\tgenome_dir\tgenome\tmem\n" > "$jobs_file"
    fi
    while read -r genome_dir genome mem; do
        job_id=$(star_index "$genome_dir" "$genome" "$mem")
        if ! [[ "$dry_run" == true ]]; then
            printf "%s\t%s\t%s\t%s\n" "$job_id" "$genome_dir" "$genome" "$mem" >> "$jobs_file"
        fi
    done < <(tail -n +2 "${script_dir}/star-index-all.tsv")
else
###############################################################################
# Check previous jobs or relaunch failed jobs
###############################################################################
    rm -f "${jobs_file}.tmp"
    if [[ "$relaunch" == true ]]; then
        printf "job_id\tgenome_dir\tgenome\tmem\n" > "${jobs_file}.tmp"
    fi
    running=0
    completed=0
    failed=0
    other=0
    while read -r job_id genome_dir genome mem; do
        state=$(get_job_state "$job_id" || true)
        state=${state:-UNKNOWN}
        relaunch_job=true
        message=""
        case "$state" in
            PENDING|RUNNING|SUSPENDED|COMPLETING|CONFIGURING|STOPPED)
                relaunch_job=false
                running=$((running + 1))
                message="INFO: Job $job_id is still running for genome $genome_dir, state: $state."
                ;;
            COMPLETED)
                relaunch_job=false
                completed=$((completed + 1))
                message="INFO: Job $job_id completed successfully for genome $genome_dir."
                ;;
            FAILED|TIMEOUT|OUT_OF_MEMORY|NODE_FAIL|PREEMPTED|DEADLINE)
                failed=$((failed + 1))
                message="ERROR: Job $job_id failed for genome $genome_dir, state: $state."
                ;;
            CANCELLED)
                other=$((other + 1))
                message="WARN: Job $job_id cancelled for genome $genome_dir."
                ;;
            *)
                relaunch_job=false
                other=$((other + 1))
                message="WARN: Unknown state $state for job $job_id and genome $genome_dir."
                ;;
        esac
        if [[ "$check" == true ]]; then
            log "$message"
        fi
        if [[ "$relaunch" == true ]]; then
            if [[ "$relaunch_job" == true ]]; then
                log "Relaunching STAR index job for genome $genome_dir..."
                job_id=$(star_index "$genome_dir" "$genome" "$mem")
                job_id=${job_id:-0}
            fi
            printf "%s\t%s\t%s\t%s\n" "$job_id" "$genome_dir" "$genome" "$mem" >> "${jobs_file}.tmp"
        fi
    done < <(tail -n +2 "$jobs_file")
    if [[ "$relaunch" == true ]]; then
        mv "${jobs_file}.tmp" "$jobs_file"
    fi
    if [[ "$check" == true ]]; then
        log
        log "Summary:"
        log "  Running:   $running"
        log "  Completed: $completed"
        log "  Failed:    $failed"
        log "  Other:     $other"
    fi
fi
log
log

if [[ "$dry_run" == true ]]; then
    log "Dry-run mode enabled — command not executed."
    exit 0
fi
