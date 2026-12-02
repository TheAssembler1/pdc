#!/bin/bash
# srun_server.sh for eager_pdc_32n.sbatch: identical, except servers use
# CXI endpoints cxi0:128 + local rank instead of cxi0:<local rank>, so they
# never overlap the clients (PDC picks cxi0:256 + local rank for clients when
# HG_HOST is unset). pdc_server, unlike the client, does not choose a CXI
# endpoint itself: with HG_HOST unset it falls back to hostname:port, which
# ofi+cxi rejects. Runs with --overlap so the servers share the job's 32
# cores/node with the clients.
#
# Required env: BIN_DIR, PDC_DATA_LOC, NUM_NODES, SERVERS_PER_NODE,
#   SERVER_TOTAL_TASKS, LOG_TAG

set -xeu

pushd "$BIN_DIR"
# pdc_server (launched without the `restart` argument, as below) never
# consults the checkpoint file or any other on-disk state -- it always
# starts with an empty in-memory metadata table (see PDC_Server_init in
# src/server/pdc_server.c: checkpoint loading is gated purely on argv[1]
# == "restart", with no existence check). But its actual per-rank state
# (checkpoint files under $PDC_TMPDIR/<rank>/, and the top-level
# discovery/address config file directly under $PDC_TMPDIR) still lives on
# disk from any previous run against this same PDC_DATA_LOC, and
# PDC_TMPDIR is set equal to PDC_DATA_LOC by the caller -- neither of
# those paths is named "pdc_data" or "pdc_tmp", so a prior rm -rf
# targeting exactly those two subdirectory names removed nothing real.
# Clear the whole directory's contents so a fresh, non-restart launch
# can never observe another run's address file or (if `restart` is ever
# used here by mistake) checkpoint.
rm -rf "${PDC_DATA_LOC:?}"/*
srun \
  -N "$NUM_NODES" \
  -n "$SERVER_TOTAL_TASKS" \
  -c 2 \
  --overlap \
  --cpu-bind=cores \
  --ntasks-per-node="$SERVERS_PER_NODE" \
  --error="server_${LOG_TAG}_${NUM_NODES}.err" \
  --output="server_${LOG_TAG}_${NUM_NODES}.log" \
  bash -c 'export HG_HOST=cxi0:$((128 + SLURM_LOCALID)); exec ./pdc_server' &
popd

# Give the servers time to stand up and publish their address info before
# any client tries to connect.
sleep 10
