/* @bruin

# Docs:
# - SQL assets: https://getbruin.com/docs/bruin/assets/sql
# - Materialization: https://getbruin.com/docs/bruin/assets/materialization
# - Quality checks: https://getbruin.com/docs/bruin/quality/available_checks

# asset name and platform are set below
default: !!bruin/noop
name: reports.trips_report
# platform type: duckdb.sql
type: duckdb.sql

depends:
  - staging.trips

materialization:
  type: table
  # strategy: time_interval
  # incremental_key: tpep_pickup_datetime
  # time_granularity: date

# define columns for a simple daily breakdown by taxi_type
columns:
  - name: taxi_type
    type: string
    description: taxi fleet (yellow/green)
    primary_key: true
  - name: date
    type: date
    description: pickup date
    primary_key: true
  - name: trip_count
    type: bigint
    description: number of trips
    checks:
      - name: non_negative

@bruin */

-- Purpose of reports:
-- - Aggregate staging data for dashboards and analytics
-- Required Bruin concepts:
-- - Filter using `{{ start_datetime }}` / `{{ end_datetime }}` for incremental runs
-- - GROUP BY your dimension + date columns

SELECT
    taxi_type,
    CAST(tpep_pickup_datetime AS DATE) AS date,
    COUNT(*) AS trip_count
FROM staging.trips
WHERE tpep_pickup_datetime >= '{{ start_datetime }}'
  AND tpep_pickup_datetime < '{{ end_datetime }}'
GROUP BY taxi_type, date
