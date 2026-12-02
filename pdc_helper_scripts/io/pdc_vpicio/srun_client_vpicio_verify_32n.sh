#!/bin/bash
# vpicio_verify for vpicio_32n.sbatch, run after the writer exits; its
# time is not part of the results CSV.
#
# Required env: BIN_DIR, NUM_NODES, CLIENT_TOTAL_TASKS, CLIENTS_PER_NODE,
#   LOG_TAG, NPARTICLES, STEPS

set -xeu

pushd "$BIN_DIR"
srun \
  --overlap \
  -N "$NUM_NODES" \
  -n "$CLIENT_TOTAL_TASKS" \
  -c 2 --cpu-bind=cores \
  --ntasks-per-node="$CLIENTS_PER_NODE" \
  --error="verify_${LOG_TAG}_${NUM_NODES}.err" \
  --output="verify_${LOG_TAG}_${NUM_NODES}.log" \
  bash -c 'unset HG_HOST; exec ./vpicio_verify "$NPARTICLES" "$STEPS"'
popd
