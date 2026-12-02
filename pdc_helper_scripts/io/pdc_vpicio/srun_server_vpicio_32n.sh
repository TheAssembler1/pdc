#!/bin/bash
# Same as srun_server_vpicio.sh, but for vpicio_32n.sbatch: servers run on
# CXI endpoints cxi0:128+ (pdc_server doesn't pick one itself; clients and
# close_server default to cxi0:256+), share the clients' cores via
# --overlap, and the srun PID is written to $SERVER_PID_FILE so the job can
# wait for these servers to exit before starting the next sweep step.
#
# Required env: BIN_DIR, PDC_DATA_LOC, NUM_NODES, SERVERS_PER_NODE,
#   SERVER_TOTAL_TASKS, LOG_TAG, SERVER_PID_FILE

set -xeu

pushd "$BIN_DIR"
rm -rf "${PDC_DATA_LOC:?}"/*
srun \
  --overlap \
  -N "$NUM_NODES" \
  -n "$SERVER_TOTAL_TASKS" \
  -c 2 --cpu-bind=cores \
  --ntasks-per-node="$SERVERS_PER_NODE" \
  --error="server_${LOG_TAG}_${NUM_NODES}.err" \
  --output="server_${LOG_TAG}_${NUM_NODES}.log" \
  bash -c 'export HG_HOST=cxi0:$((128 + SLURM_LOCALID)); exec ./pdc_server' &
echo $! > "$SERVER_PID_FILE"
popd

sleep 10
