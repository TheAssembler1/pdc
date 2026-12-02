#!/bin/bash
# vpicio writer for vpicio_32n.sbatch. The compute phase between steps is
# the BBP pi kernel in vpicio.c, run for COMPUTE_TIME seconds per step.
#
# Required env: BIN_DIR, NUM_NODES, CLIENT_TOTAL_TASKS, CLIENTS_PER_NODE,
#   LOG_TAG, NPARTICLES, STEPS, COMPUTE_TIME, TRANSFORM

set -xeu

pushd "$BIN_DIR"
srun \
  --overlap \
  -N "$NUM_NODES" \
  -n "$CLIENT_TOTAL_TASKS" \
  -c 2 --cpu-bind=cores \
  --ntasks-per-node="$CLIENTS_PER_NODE" \
  --error="client_${LOG_TAG}_${NUM_NODES}.err" \
  --output="client_${LOG_TAG}_${NUM_NODES}.log" \
  bash -c 'unset HG_HOST; exec ./vpicio "$NPARTICLES" "$STEPS" "$COMPUTE_TIME" "$TRANSFORM"'
popd
