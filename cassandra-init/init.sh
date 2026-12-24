#!/usr/bin/env bash
# init.sh: creates the keyspace and tables and loads the seed, only once.
# The Cassandra image has no init-scripts folder, so this runs in a one-shot container
# (cassandra-init) after the Cassandra service is healthy.
set -euo pipefail

HOST=cassandra

if cqlsh "$HOST" -e "SELECT keyspace_name FROM system_schema.keyspaces WHERE keyspace_name = 'shop'" | grep -qw shop; then
  echo "Keyspace 'shop' already exists: nothing to do."
  exit 0
fi

echo "Creating the schema..."
cqlsh "$HOST" -f /init/01-schema.cql

echo "Generating and loading the seed..."
bash /init/02-seed.sh > /tmp/seed.cql
if ! cqlsh "$HOST" -f /tmp/seed.cql; then
  echo "Seed failed: dropping the keyspace so the next run starts clean."
  cqlsh "$HOST" -e "DROP KEYSPACE IF EXISTS shop"
  exit 1
fi

echo "Done."