#!/usr/bin/env bash
#SBATCH --account=def-bmartin
#SBATCH --time=03:00:00
#SBATCH --cpus-per-task=1
#SBATCH --mem=1G
#SBATCH --output=transcripts-genes-%A.out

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

###############################################################################
# Help text
###############################################################################

show_help() {
    cat << END_OF_HELP
Creates Transcript to Gene mapping file.

Usage: $script_name [options] GTF

Arguments:
  GTF             FILE       GTF file (required)

Options:
  -o, --output    FILE       Output file (default: \${GTF%.*}-transcripts-genes.tsv)
  -d, --dry-run              Print commands but do not execute
  -q, --quiet                Don't show messages
  -h, --help                 Show this help

Example:
  sbatch $script_name hg38.gtf
  $script_name hg38.gtf

END_OF_HELP
}

###############################################################################
# Default values
###############################################################################

dry_run=false
quiet=false

###############################################################################
# Manual argument parsing (safe, collision-free)
###############################################################################

extra_parameters=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        -o|--output)
            output="$2"
            shift 2
            ;;
        --output=*)
            output="${1#--gtf=}"
            shift
            ;;
        -d|--dry-run)
            dry_run=true
            shift
            ;;
        -q|--quiet)
            quiet=true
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

if [[ "${#extra_parameters[@]}" -lt 1 ]]; then
    log "Error: GTF file argument is required."
    exit 1
fi
gtf="${extra_parameters[-1]}"
unset 'extra_parameters[-1]'
if [[ ! -f "${gtf:-}" ]]; then
    log "Error: GTF '${gtf:-}' does not exist."
    exit 1
fi

###############################################################################
# Default output
###############################################################################

if [[ -z "${output:-}" ]]; then
    output="${gtf%.*}-transcripts-genes.tsv"
fi

###############################################################################
# Logging + SLURM metadata + environment dump
###############################################################################

if [[ "${quiet:-}" == "false" ]]; then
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

GTF:          $gtf
Output:       $output
Dry-run:      $dry_run
Quiet:        $quiet


END_OF_PARAMETER_LOG
fi

###############################################################################
# Build command
###############################################################################

# shellcheck disable=SC2016
cmd=(
    awk -F '\t' -v OFS='\t'
    '{
        if ($3 == "transcript") {
            transcript_id=gensub(/.*transcript_id "([a-zA-Z0-9_\-\(\)]+)".*/,"\\1","1",$9);
            gene_id=gensub(/.*gene_id "([a-zA-Z0-9_\-\(\)]+)".*/,"\\1","1",$9);
            if (gene_id == $9) {gene_id = ""}
            gene_name=gensub(/.*gene_name "([a-zA-Z0-9_\-\(\)]+)".*/,"\\1","1",$9);
            if (gene_name == $9) {gene_name = ""}
            gene_biotype=gensub(/.*gene_biotype "([a-zA-Z0-9_\-\(\)]+)".*/,"\\1","1",$9);
            if (gene_biotype == $9) {gene_biotype = ""}
            print transcript_id,$1,$4,$5,$7,gene_id,gene_name,gene_biotype
        }
    }'
    "$gtf"
)

###############################################################################
# Execute command
###############################################################################

if [[ "$dry_run" == true ]] || [[ "${quiet:-}" == "false" ]]; then
  log "Command:"
  log " ${cmd[*]} > $output"
  log
  log
fi

if [[ "$dry_run" == true ]]; then
    log "Dry-run mode enabled — command not executed."
    exit 0
fi

"${cmd[@]}" > "$output"
