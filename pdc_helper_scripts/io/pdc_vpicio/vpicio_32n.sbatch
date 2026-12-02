#!/bin/bash
# VPIC-IO write (no transform) on 32 nodes with 32 client ranks/node, run
# three times in one job: 8, 16 and 32 PDC servers/node. Same workload as
# vpicio_raw.sbatch, which is left unchanged, except:
#   - the compute phase between steps is vpicio.c's BBP pi kernel instead
#     of sleep(), so servers sharing a core with a client compete with it;
#   - servers, clients and close_server all run with srun --overlap on the
#     same 32 cores/node (32 tasks x 2 hardware threads);
#   - servers use CXI endpoints cxi0:128+, clients cxi0:256+.
#
# The BBP kernel is launched back to back until COMPUTE_TIME (40 s) has
# passed; each step's launch count lands in the CSV next to its write time
# (bbp_launches_total / bbp_launches_min_rank). Fewer launches at more servers
# per node means the servers took CPU away from the simulation.
#
# Submit: sbatch vpicio_32n.sbatch
# Results and per-step logs land in ./<MM_DD_YYYY>-<jobid>/.

#SBATCH --job-name=vpicio-bbp-32n
#SBATCH --nodes=32
#SBATCH --ntasks-per-node=32
#SBATCH --cpus-per-task=2
#SBATCH --account=m2621
#SBATCH --time=00:30:00
#SBATCH --constraint=cpu
#SBATCH --qos=regular
#SBATCH --output=%x_%j.log

set -u
cd "$SLURM_SUBMIT_DIR"

source "$SLURM_SUBMIT_DIR/common.sh"
export SERVER_SWEEP="8 16 32"
export CLIENTS_PER_NODE=32
export COMPUTE_TIME=${COMPUTE_TIME:-$SLEEPTIME}
export TRANSFORM=raw

export NUM_NODES=$SLURM_JOB_NUM_NODES
export CLIENT_TOTAL_TASKS=$((NUM_NODES * CLIENTS_PER_NODE))

export BIN_DIR=${BIN_DIR:-$PWD/../../../build/bin}

# sbatch only inherits the submitting shell's environment; load the
# workspace env (<work_space>/pdc_env.sh, five levels up) and stop early if
# any binary still has unresolved libraries.
PDC_ENV=${PDC_ENV:-$SLURM_SUBMIT_DIR/../../../../../pdc_env.sh}
if [ -f "$PDC_ENV" ]; then
  source "$PDC_ENV"
fi
for b in pdc_server vpicio vpicio_verify close_server; do
  if ldd "$BIN_DIR/$b" | grep -q 'not found'; then
    echo "ERROR: $BIN_DIR/$b has missing libraries (PDC_ENV=$PDC_ENV):" >&2
    ldd "$BIN_DIR/$b" | grep 'not found' >&2
    exit 1
  fi
done
if ! strings "$BIN_DIR/vpicio" | grep -q '^vpicio_compute,'; then
  echo "ERROR: $BIN_DIR/vpicio has no BBP kernel; rebuild it (make -C build vpicio)" >&2
  exit 1
fi

export PDC_DATA_LOC=${PDC_DATA_LOC:-$SCRATCH/pdc_vpicio_bench}
export PDC_TMPDIR=${PDC_TMPDIR:-$PDC_DATA_LOC}
mkdir -p "$PDC_DATA_LOC"

export LOG_TAG=vpicio_bbp32n
OUTDIR=$PWD/$(date +%m_%d_%Y)-${SLURM_JOB_ID}
mkdir -p "$OUTDIR"
export RESULTS=$OUTDIR/results_vpicio_bbp_32n_${SLURM_JOB_ID}.csv
export SERVER_PID_FILE=$OUTDIR/.server_pid

echo "servers_per_node,mode,step,n_ranks,transform,setup_s,write_s,step_total_s,compute_s,bbp_launches_total,bbp_launches_min_rank,avg_close_s,total_with_close_s,last_step_write_s" > "$RESULTS"

for SERVERS_PER_NODE in $SERVER_SWEEP; do
  export SERVERS_PER_NODE
  export SERVER_TOTAL_TASKS=$((NUM_NODES * SERVERS_PER_NODE))

  echo "=== $(date +%T) ${SERVERS_PER_NODE} servers/node; job steps still running:"
  squeue -h -s -j "$SLURM_JOB_ID" -o '%i %j %T %M'

  ./srun_server_vpicio_32n.sh
  ./srun_client_vpicio_32n.sh
  ./srun_client_vpicio_verify_32n.sh
  ./srun_close_server_vpicio_32n.sh

  # Don't start the next server count until these servers have exited and
  # released their cores and CXI endpoints.
  server_pid=$(cat "$SERVER_PID_FILE")
  for _ in $(seq 60); do
    kill -0 "$server_pid" 2>/dev/null || break
    sleep 2
  done
  if kill -0 "$server_pid" 2>/dev/null; then
    echo "WARNING: ${SERVERS_PER_NODE}-server step still running 120s after close_server; killing it" >&2
    kill "$server_pid" 2>/dev/null
    sleep 10
  fi

  CLIENT_LOG="$BIN_DIR/client_${LOG_TAG}_${NUM_NODES}.log"
  CLOSE_LOG="$BIN_DIR/close_server_${LOG_TAG}_${NUM_NODES}.log"
  avg_close_s=$(grep 'total close time' "$CLOSE_LOG" 2>/dev/null | \
    sed -n 's/.*total close time = \([0-9.]*\).*/\1/p' | \
    awk '{sum+=$1; n++} END{if(n>0) printf "%.6f", sum/n; else print "0"}')
  last_step_write_s=$(grep '^vpicio,' "$CLIENT_LOG" 2>/dev/null | tail -1 | awk -F, '{print $6}')

  # vpicio,step,n_ranks,transform,setup_s,write_s,step_total_s
  # vpicio_compute,step,n_ranks,compute_s,launches_total,launches_min,launches_max,checksum
  # The last step has no compute phase, so its compute columns stay empty.
  if grep -q '^vpicio,' "$CLIENT_LOG" 2>/dev/null; then
    grep '^vpicio' "$CLIENT_LOG" | awk -F, -v OFS=, -v srv="$SERVERS_PER_NODE" \
        -v avgclose="$avg_close_s" -v laststep="$last_step_write_s" '
      $1 == "vpicio_compute" { cs[$2] = $4; dt[$2] = $5; dm[$2] = $6; next }
      $1 == "vpicio" && NF == 7 {
        print srv, $0, cs[$2], dt[$2], dm[$2], avgclose, ($7 + avgclose), laststep
      }' >> "$RESULTS"
  else
    echo "${SERVERS_PER_NODE},vpicio,FAILED,${CLIENT_TOTAL_TASKS}" >> "$RESULTS"
  fi

  for f in "$BIN_DIR"/*"${LOG_TAG}"*"_${NUM_NODES}".log "$BIN_DIR"/*"${LOG_TAG}"*"_${NUM_NODES}".err; do
    [ -e "$f" ] || continue
    cp "$f" "$OUTDIR/${SERVERS_PER_NODE}servers_$(basename "$f")"
  done
done

rm -f "$SERVER_PID_FILE"
mv "$PWD/${SLURM_JOB_NAME}_${SLURM_JOB_ID}.log" "$OUTDIR/" 2>/dev/null || true

echo "Done. Results in $RESULTS"
