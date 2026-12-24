-- 01-schema.cql: keyspace and tables for product events.
-- In Cassandra the tables are designed from the queries, not from the entities:
-- one table per question, no JOINs.

-- Single local node, so replication factor 1. A real cluster would use
-- NetworkTopologyStrategy with a replication factor of 3.
CREATE KEYSPACE IF NOT EXISTS shop
  WITH replication = {'class': 'SimpleStrategy', 'replication_factor': 1};

-- Question 1: "what were the latest events of product X on day Y?"
-- The partition key is (product_id, day): one partition per product per day, so partitions
-- stay small and bounded. Events inside a partition are stored newest first.
-- product_id is a plain reference to PostgreSQL; visitor_id is the cookie id used in MongoDB.
-- Events expire after 90 days (7776000 seconds), like a TTL in Redis.
CREATE TABLE IF NOT EXISTS shop.product_events (
  product_id int,
  day        date,
  event_time timestamp,
  event_id   uuid,
  event_type text,          -- 'view', 'add_to_cart' or 'like'
  visitor_id text,
  PRIMARY KEY ((product_id, day), event_time, event_id)
) WITH CLUSTERING ORDER BY (event_time DESC, event_id ASC)
  AND default_time_to_live = 7776000;

-- Question 2: "how many views, cart additions and likes did product X have on each day?"
-- Counter columns are incremented by the API (UPDATE ... SET views = views + 1).
CREATE TABLE IF NOT EXISTS shop.product_daily_counts (
  product_id   int,
  day          date,
  views        counter,
  add_to_carts counter,
  likes        counter,
  PRIMARY KEY (product_id, day)
) WITH CLUSTERING ORDER BY (day DESC);
