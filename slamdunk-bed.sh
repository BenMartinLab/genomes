#!/usr/bin/env bash
#SBATCH --account=def-bmartin
#SBATCH --time=03:00:00
#SBATCH --cpus-per-task=1
#SBATCH --mem=1G
#SBATCH --output=slamdunk-bed-%A.out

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
Creates BED file to use with SlamDunk.

Usage: $script_name [options] GTF

Arguments:
  GTF             FILE       GTF file (required)

Options:
  -o, --output    FILE       Output file (default: \${GTF}-transcripts.bed)
  -d, --dry-run              Print commands but do not execute
  -q, --quiet                Don't show messages
  -h, --help                 Show this help

Example:
  sbatch $script_name --gtf hg38.gtf --output hg38-transcripts.bed
  $script_name --gtf hg38.gtf --output hg38-transcripts.bed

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
        -g|--gtf)
            gtf="$2"
            shift 2
            ;;
        --gtf=*)
            gtf="${1#--gtf=}"
            shift
            ;;
        -o|--output)
            output="$2"
            shift 2
            ;;
        --output=*)
            output="${1#--output=}"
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
    output="${gtf%.*}-transcripts.bed"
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

GTF:         $gtf
Output:      $output
Dry-run:     $dry_run
Quiet:       $quiet


END_OF_PARAMETER_LOG
fi

###############################################################################
# Build command
###############################################################################

# shellcheck disable=SC2016
cmd1=(
    awk -F '\t' -v OFS='\t'
    '{
        transcript_id=gensub(/.*transcript_id "([a-zA-Z0-9_\-\(\)]+)".*/,"\\1","1",$9);
        transcript_biotype=gensub(/.*transcript_biotype "([a-zA-Z0-9_\-\(\)]+)".*/,"\\1","1",$9);

        # Use only transcripts type.
        if ($3 == "transcript") {
            # Use only protein_coding (mRNA), *RNA or pseudogene biotype.
            if (transcript_biotype ~ /.*RNA/ || transcript_biotype == "protein_coding" || transcript_biotype == "pseudogene") {
                print $1,$4,$5,transcript_id,0,$7
            }
        }
    }'
    "$gtf"
)
cmd2=(
    sort "-k1,1" "-k2,2n"
)

###############################################################################
# Execute command
###############################################################################

if [[ "$dry_run" == true ]] || [[ "${quiet:-}" == "false" ]]; then
  log "Command:"
  log " ${cmd1[*]} | LC_ALL=C ${cmd2[*]} > $output"
  log
  log
fi

if [[ "$dry_run" == true ]]; then
    log "Dry-run mode enabled — command not executed."
    exit 0
fi

"${cmd1[@]}" | LC_ALL=C "${cmd2[@]}" > "$output"
