#!/bin/bash
# srun_client_eager.sh for eager_pdc_32n.sbatch: identical, except HG_HOST
# is left unset so PDC picks each client's CXI endpoint itself (cxi0:256 +
# local rank on Perlmutter), clear of the servers' (cxi0:128 + local rank,
# see srun_server_32n.sh) at any server count up to 127 per node. Runs
# with --overlap on the same 32 cores/node as the servers.
#
# Required env: BIN_DIR, NUM_NODES, CLIENTS_PER_NODE, CLIENT_TOTAL_TASKS,
#   N_ELEM, LOG_TAG, RESULTS

set -xeu

pushd "$BIN_DIR"
srun \
  -N "$NUM_NODES" \
  -n "$CLIENT_TOTAL_TASKS" \
  -c 2 \
  --overlap \
  --cpu-bind=cores \
  --ntasks-per-node="$CLIENTS_PER_NODE" \
  --output="client_${LOG_TAG}_${NUM_NODES}.log" \
  --error="client_${LOG_TAG}_${NUM_NODES}.err" \
  bash -c 'unset HG_HOST; exec ./bench_magnitude eager "$N_ELEM"'
popd

# One CSV line per timestep (N_TIMESTEPS=3 in bench_magnitude.c).
lines=$(grep "^eager," "$BIN_DIR/client_${LOG_TAG}_${NUM_NODES}.log" || true)
if [ -z "$lines" ]; then
  echo "eager,FAILED,${CLIENT_TOTAL_TASKS},${N_ELEM},FAILED" >> "$RESULTS"
else
  echo "$lines" >> "$RESULTS"
fi
