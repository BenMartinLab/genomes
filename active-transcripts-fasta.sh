#!/bin/bash
#SBATCH --account=def-bmartin
#SBATCH --time=03:00:00
#SBATCH --cpus-per-task=1
#SBATCH --mem=1G
#SBATCH --output=active-transcripts-fasta-%A.out

set -euo pipefail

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
Usage: $script_name [options] FASTA GTF

Arguments:
  FASTA           FILE       FASTA file of genome (required)
  GTF             FILE       GTF file (required)

Options:
  -f, --fasta     FILE       FASTA output with spliced exons for each transcript (default: \${FASTA}-active-transcripts.fa)
  -g, --gtf       FILE       GTF output containing active transcripts (default: \${GTF}-active-transcripts.gtf)
  -d, --dry-run              Print commands but do not execute
  -q, --quiet                Don't show messages
  -h, --help                 Show this help

Example:
  sbatch $script_name -g hg38-active-transcripts.gtf -f hg38-active-transcripts.fa hg38.fa hg38.gtf
  $script_name -g hg38-active-transcripts.gtf -f hg38-active-transcripts.fa hg38.fa hg38.gtf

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
        -f|--fasta)
            fasta_output="$2"
            shift 2
            ;;
        --fasta=*)
            fasta_output="${1#--fasta=}"
            shift
            ;;
        -g|--gtf)
            gtf_output="$2"
            shift 2
            ;;
        --gtf=*)
            gtf_output="${1#--gtf=}"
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
    echo "Error: FASTA file argument is required." >&2
    exit 1
fi
if [[ "${#extra_parameters[@]}" -lt 2 ]]; then
    echo "Error: GTF file argument is required." >&2
    exit 1
fi
fasta_index="${#extra_parameters[@]}"
fasta_index=$((fasta_index - 2))
fasta="${extra_parameters[fasta_index]}"
gtf_index="${#extra_parameters[@]}"
gtf_index=$((gtf_index - 1))
gtf="${extra_parameters[gtf_index]}"
unset 'extra_parameters[-1]'
unset 'extra_parameters[-1]'
if [[ ! -f "${fasta:-}" ]]; then
    echo "Error: FASTA '${fasta:-}' does not exist." >&2
    exit 1
fi
if [[ ! -f "${gtf:-}" ]]; then
    echo "Error: GTF '${gtf:-}' does not exist." >&2
    exit 1
fi

###############################################################################
# Default outputs
###############################################################################

if [[ -z "${fasta_output:-}" ]]; then
    fasta_output="${fasta%.*}-active-transcripts.fa"
fi
if [[ -z "${gtf_output:-}" ]]; then
    gtf_output="${gtf%.*}-active-transcripts.gtf"
fi

###############################################################################
# Logging + SLURM metadata + environment dump
###############################################################################

if [[ "${quiet:-}" == "false" ]]; then
    cat << END_OF_SLURM_LOG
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
        echo "Environment dump:"
        env | sort
    fi
    cat << END_OF_PARAMETER_LOG
------------------------------------------------------------

FASTA:        $fasta
GTF:          $gtf
FASTA output: $fasta_output
GTF output:   $gtf_output
Dry-run:      $dry_run
Quiet:        $quiet


END_OF_PARAMETER_LOG
fi

###############################################################################
# Build command
###############################################################################

# shellcheck disable=SC2016
cmd1=(
    awk -F '\t' -v OFS='\t'
    '{
        gene_biotype=gensub(/.*gene_biotype "([a-zA-Z0-9_\-\(\)]+)".*/,"\\1","1",$9);
        transcript_support_level=gensub(/.*transcript_support_level "([a-zA-Z0-9_\-\(\)]+)".*/,"\\1","1",$9);

        # Skip gene type.
        if ($3 == "gene") {
            next;
        }
        # Use only protein_coding (mRNA), snRNA or non-suspect transcripts.
        if (gene_biotype == "protein_coding" || gene_biotype == "snRNA" ||
              (transcript_support_level ~ /[0-9]+/ && transcript_support_level < 4)) {
           print $0
        }
    }'
    "$gtf"
)
cmd2=(
    gffread
    -g "$fasta"
    -w "$fasta_output"
    "${extra_parameters[@]}"
    "$gtf_output"
)

###############################################################################
# Execute command
###############################################################################

if [[ "$dry_run" == true ]] || [[ "${quiet:-}" == "false" ]]; then
  echo "Commands:"
  printf " %q " "${cmd1[@]}"
  printf " > "
  printf " %q " "$gtf_output"
  printf " %q " "${cmd2[@]}"
  echo
  echo
fi

if [[ "$dry_run" == true ]]; then
    echo "Dry-run mode enabled — command not executed."
    exit 0
fi

"${cmd1[@]}" > "$gtf_output"
"${cmd2[@]}"
