BEGIN;

CREATE INDEX IF NOT EXISTS coursework_snapshot_field_idx
  ON coursework.reserve_snapshot (field_id);

CREATE INDEX IF NOT EXISTS coursework_snapshot_positive_detail_idx
  ON coursework.reserve_snapshot (field_id, commodity_id, metric_id) INCLUDE (quantity)
  WHERE quantity > 0;

CREATE INDEX IF NOT EXISTS coursework_snapshot_release_brin
  ON coursework.reserve_snapshot USING brin (version_id) WITH (pages_per_range = 4);

COMMIT;
