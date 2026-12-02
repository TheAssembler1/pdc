#!/bin/bash
# PDC DataFlyway (eager) magnitude analysis on 32 nodes with 32 client
# ranks/node, run three times in one job: 8, 16 and 32 PDC servers/node.
# Same workflow as eager_pdc.sbatch, which is left unchanged; this job only
# overrides the sweep and uses the *_32n.sh steps, which leave HG_HOST unset
# so PDC picks non-overlapping CXI endpoints itself (servers cxi0:128+,
# clients cxi0:256+). The originals hard-code cxi0:<local rank> for servers
# and +8 for clients, which only works up to 8 servers/node.
#
# Each node gets 32 cores (32 tasks x 2 hardware threads). Servers, clients
# and close_server all run with srun --overlap on those same 32 cores, so at
# 32 servers/node every core runs one server and one client.
#
# Submit: sbatch eager_pdc_32n.sbatch
# Results and per-step logs land in ./<MM_DD_YYYY>-<jobid>/.

#SBATCH --job-name=pdc-eager-magnitude-32n
#SBATCH --nodes=32
#SBATCH --ntasks-per-node=32
#SBATCH --cpus-per-task=2
#SBATCH --account=m2621
#SBATCH --time=01:15:00
#SBATCH --constraint=cpu
#SBATCH --qos=regular
#SBATCH --output=%x_%j.log

set -u
cd "$SLURM_SUBMIT_DIR"

source "$SLURM_SUBMIT_DIR/../../common.sh"
# Servers and clients overlap on the 32 cores/node allocated above.
export SERVER_SWEEP="8 16 32"
export CLIENTS_PER_NODE=32

export NUM_NODES=$SLURM_JOB_NUM_NODES
export CLIENT_TOTAL_TASKS=$((NUM_NODES * CLIENTS_PER_NODE))

export BIN_DIR=${BIN_DIR:-$PWD/../../../../build/bin}

# sbatch only inherits the submitting shell's environment, so a job
# submitted from a fresh login can't find libmercury. Source the workspace
# env script (default: <work_space>/pdc_env.sh, six levels up from here),
# then refuse to start if any binary still has unresolved libraries.
PDC_ENV=${PDC_ENV:-$SLURM_SUBMIT_DIR/../../../../../../pdc_env.sh}
if [ -f "$PDC_ENV" ]; then
  source "$PDC_ENV"
fi
for b in pdc_server bench_magnitude close_server; do
  if ldd "$BIN_DIR/$b" | grep -q 'not found'; then
    echo "ERROR: $BIN_DIR/$b has missing libraries (PDC_ENV=$PDC_ENV):" >&2
    ldd "$BIN_DIR/$b" | grep 'not found' >&2
    exit 1
  fi
done
export PDC_DATA_LOC=${PDC_DATA_LOC:-$SCRATCH/pdc_analysis_bench}
export PDC_TMPDIR=${PDC_TMPDIR:-$PDC_DATA_LOC}
mkdir -p "$PDC_DATA_LOC"

export LOG_TAG=eager32n
OUTDIR=$PWD/$(date +%m_%d_%Y)-${SLURM_JOB_ID}
mkdir -p "$OUTDIR"
export RESULTS=$OUTDIR/results_eager_32n_${SLURM_JOB_ID}.csv

echo "servers_per_node,mode,step,n_ranks,n_elem,setup_s,write_s,readback_s,compute_s,writeback_s,confirm_read_s,step_total_s,bad,avg_close_s,total_with_close_s" > "$RESULTS"

for SERVERS_PER_NODE in $SERVER_SWEEP; do
  export SERVERS_PER_NODE
  export SERVER_TOTAL_TASKS=$((NUM_NODES * SERVERS_PER_NODE))

  ./srun_server_32n.sh
  STEP_RAW=$(mktemp "$OUTDIR/.step_raw.XXXXXX")
  RESULTS="$STEP_RAW" ./srun_client_eager_32n.sh
  ./srun_close_server_32n.sh

  CLOSE_LOG="$BIN_DIR/close_server_${LOG_TAG}_${NUM_NODES}.log"
  avg_close_s=$(grep 'total close time' "$CLOSE_LOG" 2>/dev/null | \
    sed -n 's/.*total close time = \([0-9.]*\).*/\1/p' | \
    awk '{sum+=$1; n++} END{if(n>0) printf "%.6f", sum/n; else print "0"}')
  awk -F, -v OFS=, -v avgclose="$avg_close_s" -v srv="$SERVERS_PER_NODE" '
    NF==12 { print srv, $0, avgclose, ($11 + avgclose); next }
    { print srv, $0 }
  ' "$STEP_RAW" >> "$RESULTS"
  rm -f "$STEP_RAW"

  # BIN_DIR log names are keyed only by node count, so copy them out
  # before the next sweep step overwrites them.
  for f in "$BIN_DIR"/*"${LOG_TAG}"*"_${NUM_NODES}".log "$BIN_DIR"/*"${LOG_TAG}"*"_${NUM_NODES}".err; do
    [ -e "$f" ] || continue
    cp "$f" "$OUTDIR/${SERVERS_PER_NODE}servers_$(basename "$f")"
  done
done

mv "$PWD/${SLURM_JOB_NAME}_${SLURM_JOB_ID}.log" "$OUTDIR/" 2>/dev/null || true

echo "Done. Results in $RESULTS"
