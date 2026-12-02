#!/bin/bash
# srun_client_eager.sh for eager_pdc_32n.sbatch: identical, except each
# client's CXI endpoint starts after the servers' (servers use
# cxi0:0..SERVERS_PER_NODE-1, see srun_server.sh) instead of at a fixed
# +8, so 16 and 32 servers/node don't collide with the clients.
#
# Required env: BIN_DIR, NUM_NODES, CLIENTS_PER_NODE, CLIENT_TOTAL_TASKS,
#   SERVERS_PER_NODE, N_ELEM, LOG_TAG, RESULTS

set -xeu

pushd "$BIN_DIR"
srun \
  -N "$NUM_NODES" \
  -n "$CLIENT_TOTAL_TASKS" \
  --ntasks-per-node="$CLIENTS_PER_NODE" \
  --output="client_${LOG_TAG}_${NUM_NODES}.log" \
  --error="client_${LOG_TAG}_${NUM_NODES}.err" \
  bash -c 'export HG_HOST=cxi0:$((SLURM_LOCALID + SERVERS_PER_NODE)); exec ./bench_magnitude eager "$N_ELEM"'
popd

# One CSV line per timestep (N_TIMESTEPS=3 in bench_magnitude.c).
lines=$(grep "^eager," "$BIN_DIR/client_${LOG_TAG}_${NUM_NODES}.log" || true)
if [ -z "$lines" ]; then
  echo "eager,FAILED,${CLIENT_TOTAL_TASKS},${N_ELEM},FAILED" >> "$RESULTS"
else
  echo "$lines" >> "$RESULTS"
fi
