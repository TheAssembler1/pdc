#!/bin/bash
# srun_close_server.sh for eager_pdc_32n.sbatch: identical, except HG_HOST
# is left unset so PDC picks the close_server endpoints itself (cxi0:256 +
# local rank, clear of the servers' cxi0:128 + local rank). --overlap is
# required: the server step still holds the job's cores while this runs.
#
# Required env: BIN_DIR, NUM_NODES, SERVERS_PER_NODE, SERVER_TOTAL_TASKS,
#   LOG_TAG

set -xeu

pushd "$BIN_DIR"
srun \
  -N "$NUM_NODES" \
  -n "$SERVER_TOTAL_TASKS" \
  -c 2 \
  --overlap \
  --cpu-bind=cores \
  --ntasks-per-node="$SERVERS_PER_NODE" \
  --error="close_server_${LOG_TAG}_${NUM_NODES}.err" \
  --output="close_server_${LOG_TAG}_${NUM_NODES}.log" \
  bash -c 'unset HG_HOST; exec ./close_server'
popd

# Let the backgrounded server step fully exit before the job script moves on.
sleep 2
