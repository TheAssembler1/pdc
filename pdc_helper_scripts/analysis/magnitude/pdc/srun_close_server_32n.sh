#!/bin/bash
# srun_close_server.sh for eager_pdc_32n.sbatch: identical, except the
# close_server endpoints start after the servers' (cxi0:SERVERS_PER_NODE+)
# instead of at a fixed +8, which collides with 16 or 32 servers/node.
#
# Required env: BIN_DIR, NUM_NODES, SERVERS_PER_NODE, SERVER_TOTAL_TASKS,
#   LOG_TAG

set -xeu

pushd "$BIN_DIR"
srun \
  -N "$NUM_NODES" \
  -n "$SERVER_TOTAL_TASKS" \
  --ntasks-per-node="$SERVERS_PER_NODE" \
  --error="close_server_${LOG_TAG}_${NUM_NODES}.err" \
  --output="close_server_${LOG_TAG}_${NUM_NODES}.log" \
  bash -c 'export HG_HOST=cxi0:$((SLURM_LOCALID + SERVERS_PER_NODE)); exec ./close_server'
popd

# Let the backgrounded server step fully exit before the job script moves on.
sleep 2
