#!/bin/bash
# close_server for vpicio_32n.sbatch; prints one "total close time" line
# per server rank, which the job averages into avg_close_s.
#
# Required env: BIN_DIR, NUM_NODES, SERVER_TOTAL_TASKS, SERVERS_PER_NODE,
#   LOG_TAG

set -xeu

pushd "$BIN_DIR"
srun \
  --overlap \
  -N "$NUM_NODES" \
  -n "$SERVER_TOTAL_TASKS" \
  -c 2 --cpu-bind=cores \
  --ntasks-per-node="$SERVERS_PER_NODE" \
  --error="close_server_${LOG_TAG}_${NUM_NODES}.err" \
  --output="close_server_${LOG_TAG}_${NUM_NODES}.log" \
  bash -c 'unset HG_HOST; exec ./close_server'
popd
